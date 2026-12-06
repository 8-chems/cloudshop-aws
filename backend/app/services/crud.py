"""Business logic for all entities."""

import logging
from decimal import Decimal
from typing import Any

from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, selectinload

from app.models import Category, Customer, Order, OrderItem, Product
from app.schemas import entities as s
from app.services.errors import BusinessRuleError, ConflictError, NotFoundError

logger = logging.getLogger(__name__)


def _paginate(db: Session, stmt: Any, page: int, page_size: int) -> tuple[list[Any], int]:
    total = db.scalar(select(func.count()).select_from(stmt.order_by(None).subquery())) or 0
    rows = db.scalars(stmt.offset((page - 1) * page_size).limit(page_size)).unique().all()
    return list(rows), total


def _get_or_404(db: Session, model: type, entity_id: int, label: str) -> Any:
    obj = db.get(model, entity_id)
    if obj is None:
        raise NotFoundError(label, entity_id)
    return obj


def _commit(db: Session) -> None:
    try:
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        logger.warning("Integrity error: %s", exc.orig)
        raise ConflictError("Constraint violation (duplicate or referenced record)") from exc


# ---------------- Categories ----------------
def list_categories(db: Session) -> list[Category]:
    return list(db.scalars(select(Category).order_by(Category.name)))


def create_category(db: Session, data: s.CategoryCreate) -> Category:
    obj = Category(**data.model_dump())
    db.add(obj)
    _commit(db)
    return obj


def update_category(db: Session, cid: int, data: s.CategoryUpdate) -> Category:
    obj = _get_or_404(db, Category, cid, "Category")
    for k, v in data.model_dump(exclude_unset=True).items():
        setattr(obj, k, v)
    _commit(db)
    return obj


def delete_category(db: Session, cid: int) -> None:
    db.delete(_get_or_404(db, Category, cid, "Category"))
    _commit(db)


# ---------------- Customers ----------------
def list_customers(
    db: Session, page: int, page_size: int, search: str | None, country: str | None
) -> tuple[list[Customer], int]:
    stmt = select(Customer).order_by(Customer.id.desc())
    if search:
        like = f"%{search}%"
        stmt = stmt.where(
            or_(
                Customer.first_name.ilike(like),
                Customer.last_name.ilike(like),
                Customer.email.ilike(like),
            )
        )
    if country:
        stmt = stmt.where(Customer.country == country)
    return _paginate(db, stmt, page, page_size)


def get_customer(db: Session, cid: int) -> Customer:
    return _get_or_404(db, Customer, cid, "Customer")


def create_customer(db: Session, data: s.CustomerCreate) -> Customer:
    obj = Customer(**data.model_dump())
    db.add(obj)
    _commit(db)
    return obj


def update_customer(db: Session, cid: int, data: s.CustomerUpdate) -> Customer:
    obj = get_customer(db, cid)
    for k, v in data.model_dump(exclude_unset=True).items():
        setattr(obj, k, v)
    _commit(db)
    return obj


def delete_customer(db: Session, cid: int) -> None:
    db.delete(get_customer(db, cid))
    _commit(db)


# ---------------- Products ----------------
def list_products(
    db: Session,
    page: int,
    page_size: int,
    search: str | None,
    category_id: int | None,
    min_price: Decimal | None,
    max_price: Decimal | None,
) -> tuple[list[Product], int]:
    stmt = select(Product).order_by(Product.id.desc())
    if search:
        like = f"%{search}%"
        stmt = stmt.where(or_(Product.name.ilike(like), Product.sku.ilike(like)))
    if category_id is not None:
        stmt = stmt.where(Product.category_id == category_id)
    if min_price is not None:
        stmt = stmt.where(Product.price >= min_price)
    if max_price is not None:
        stmt = stmt.where(Product.price <= max_price)
    return _paginate(db, stmt, page, page_size)


def get_product(db: Session, pid: int) -> Product:
    return _get_or_404(db, Product, pid, "Product")


def create_product(db: Session, data: s.ProductCreate) -> Product:
    if data.category_id is not None:
        _get_or_404(db, Category, data.category_id, "Category")
    obj = Product(**data.model_dump())
    db.add(obj)
    _commit(db)
    return obj


def update_product(db: Session, pid: int, data: s.ProductUpdate) -> Product:
    obj = get_product(db, pid)
    changes = data.model_dump(exclude_unset=True)
    if changes.get("category_id") is not None:
        _get_or_404(db, Category, changes["category_id"], "Category")
    for k, v in changes.items():
        setattr(obj, k, v)
    _commit(db)
    return obj


def delete_product(db: Session, pid: int) -> None:
    db.delete(get_product(db, pid))
    _commit(db)


# ---------------- Orders ----------------
def list_orders(
    db: Session,
    page: int,
    page_size: int,
    status: str | None,
    customer_id: int | None,
) -> tuple[list[Order], int]:
    stmt = select(Order).options(selectinload(Order.items)).order_by(Order.id.desc())
    if status:
        stmt = stmt.where(Order.status == status)
    if customer_id is not None:
        stmt = stmt.where(Order.customer_id == customer_id)
    return _paginate(db, stmt, page, page_size)


def get_order(db: Session, oid: int) -> Order:
    obj = db.scalars(
        select(Order).options(selectinload(Order.items)).where(Order.id == oid)
    ).first()
    if obj is None:
        raise NotFoundError("Order", oid)
    return obj


def create_order(db: Session, data: s.OrderCreate) -> Order:
    get_customer(db, data.customer_id)
    order = Order(customer_id=data.customer_id, status="pending")
    total = Decimal("0")
    seen: set[int] = set()
    for line in data.items:
        if line.product_id in seen:
            raise BusinessRuleError(f"Duplicate product {line.product_id} in order")
        seen.add(line.product_id)
        product = get_product(db, line.product_id)
        if product.stock < line.quantity:
            raise BusinessRuleError(
                f"Insufficient stock for product {product.id} "
                f"(available {product.stock}, requested {line.quantity})"
            )
        product.stock -= line.quantity
        order.items.append(
            OrderItem(product_id=product.id, quantity=line.quantity, unit_price=product.price)
        )
        total += product.price * line.quantity
    order.total_amount = total
    db.add(order)
    _commit(db)
    return get_order(db, order.id)


def update_order_status(db: Session, oid: int, data: s.OrderUpdate) -> Order:
    order = get_order(db, oid)
    if order.status == "cancelled" and data.status != "cancelled":
        raise BusinessRuleError("A cancelled order cannot be reopened")
    if data.status == "cancelled" and order.status != "cancelled":
        for item in order.items:  # restock
            item.product.stock += item.quantity
    order.status = data.status
    _commit(db)
    return order


def delete_order(db: Session, oid: int) -> None:
    order = get_order(db, oid)
    if order.status != "cancelled":
        for item in order.items:
            item.product.stock += item.quantity
    db.delete(order)
    _commit(db)


# ---------------- Stats ----------------
def overview(db: Session) -> dict[str, Any]:
    revenue = db.scalar(
        select(func.coalesce(func.sum(Order.total_amount), 0)).where(
            Order.status.in_(["paid", "shipped"])
        )
    )
    return {
        "customers": db.scalar(select(func.count(Customer.id))) or 0,
        "products": db.scalar(select(func.count(Product.id))) or 0,
        "orders": db.scalar(select(func.count(Order.id))) or 0,
        "revenue": revenue or Decimal("0"),
    }
