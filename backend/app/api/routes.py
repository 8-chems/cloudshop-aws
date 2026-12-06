"""REST routes. All endpoints are mounted under /api by main.py."""

from decimal import Decimal
from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Response, status
from sqlalchemy import inspect, text
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.db import engine, get_db
from app.schemas import entities as s
from app.schemas.common import Page
from app.services import crud

DB = Annotated[Session, Depends(get_db)]
PageNum = Annotated[int, Query(ge=1)]
PageSize = Annotated[int, Query(ge=1, le=100)]

router = APIRouter()


# ---------------- Health & stats ----------------
@router.get("/health", tags=["system"], summary="Liveness + database check")
def health(db: DB) -> dict[str, str]:
    db.execute(text("SELECT 1"))
    return {"status": "ok", "database": "up"}


@router.get("/stats/overview", tags=["system"], summary="Headline numbers")
def stats_overview(db: DB) -> dict[str, object]:
    return crud.overview(db)


def require_admin(x_api_key: Annotated[str | None, Header()] = None) -> None:
    expected = get_settings().admin_api_key
    if not expected or x_api_key != expected:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Admin API key required")


@router.get(
    "/admin/db-info",
    tags=["system"],
    summary="Read-only database inspection (tables, columns, row counts)",
    dependencies=[Depends(require_admin)],
)
def db_info() -> list[dict[str, object]]:
    insp = inspect(engine)
    out: list[dict[str, object]] = []
    with engine.connect() as conn:
        for table in sorted(insp.get_table_names()):
            # table names come from the inspector, never from user input
            count: int = conn.execute(text(f'SELECT COUNT(*) FROM "{table}"')).scalar_one()
            out.append(
                {
                    "table": table,
                    "rows": count,
                    "columns": [
                        {"name": c["name"], "type": str(c["type"]), "nullable": c["nullable"]}
                        for c in insp.get_columns(table)
                    ],
                    "indexes": [i["name"] for i in insp.get_indexes(table)],
                }
            )
    return out


# ---------------- Categories ----------------
@router.get("/categories", response_model=list[s.CategoryOut], tags=["categories"])
def list_categories(db: DB):
    return crud.list_categories(db)


@router.post(
    "/categories",
    response_model=s.CategoryOut,
    status_code=status.HTTP_201_CREATED,
    tags=["categories"],
)
def create_category(data: s.CategoryCreate, db: DB):
    return crud.create_category(db, data)


@router.patch("/categories/{category_id}", response_model=s.CategoryOut, tags=["categories"])
def update_category(category_id: int, data: s.CategoryUpdate, db: DB):
    return crud.update_category(db, category_id, data)


@router.delete(
    "/categories/{category_id}", status_code=status.HTTP_204_NO_CONTENT, tags=["categories"]
)
def delete_category(category_id: int, db: DB) -> Response:
    crud.delete_category(db, category_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ---------------- Customers ----------------
@router.get("/customers", response_model=Page[s.CustomerOut], tags=["customers"])
def list_customers(
    db: DB,
    page: PageNum = 1,
    page_size: PageSize = 20,
    search: str | None = None,
    country: str | None = None,
):
    items, total = crud.list_customers(db, page, page_size, search, country)
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post(
    "/customers",
    response_model=s.CustomerOut,
    status_code=status.HTTP_201_CREATED,
    tags=["customers"],
)
def create_customer(data: s.CustomerCreate, db: DB):
    return crud.create_customer(db, data)


@router.get("/customers/{customer_id}", response_model=s.CustomerOut, tags=["customers"])
def get_customer(customer_id: int, db: DB):
    return crud.get_customer(db, customer_id)


@router.put("/customers/{customer_id}", response_model=s.CustomerOut, tags=["customers"])
@router.patch("/customers/{customer_id}", response_model=s.CustomerOut, tags=["customers"])
def update_customer(customer_id: int, data: s.CustomerUpdate, db: DB):
    return crud.update_customer(db, customer_id, data)


@router.delete(
    "/customers/{customer_id}", status_code=status.HTTP_204_NO_CONTENT, tags=["customers"]
)
def delete_customer(customer_id: int, db: DB) -> Response:
    crud.delete_customer(db, customer_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ---------------- Products ----------------
@router.get("/products", response_model=Page[s.ProductOut], tags=["products"])
def list_products(
    db: DB,
    page: PageNum = 1,
    page_size: PageSize = 20,
    search: str | None = None,
    category_id: int | None = None,
    min_price: Decimal | None = Query(default=None, ge=0),
    max_price: Decimal | None = Query(default=None, ge=0),
):
    items, total = crud.list_products(
        db, page, page_size, search, category_id, min_price, max_price
    )
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post(
    "/products",
    response_model=s.ProductOut,
    status_code=status.HTTP_201_CREATED,
    tags=["products"],
)
def create_product(data: s.ProductCreate, db: DB):
    return crud.create_product(db, data)


@router.get("/products/{product_id}", response_model=s.ProductOut, tags=["products"])
def get_product(product_id: int, db: DB):
    return crud.get_product(db, product_id)


@router.put("/products/{product_id}", response_model=s.ProductOut, tags=["products"])
@router.patch("/products/{product_id}", response_model=s.ProductOut, tags=["products"])
def update_product(product_id: int, data: s.ProductUpdate, db: DB):
    return crud.update_product(db, product_id, data)


@router.delete(
    "/products/{product_id}", status_code=status.HTTP_204_NO_CONTENT, tags=["products"]
)
def delete_product(product_id: int, db: DB) -> Response:
    crud.delete_product(db, product_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# ---------------- Orders ----------------
@router.get("/orders", response_model=Page[s.OrderOut], tags=["orders"])
def list_orders(
    db: DB,
    page: PageNum = 1,
    page_size: PageSize = 20,
    status_filter: str | None = Query(default=None, alias="status"),
    customer_id: int | None = None,
):
    items, total = crud.list_orders(db, page, page_size, status_filter, customer_id)
    return Page(items=items, total=total, page=page, page_size=page_size)


@router.post(
    "/orders",
    response_model=s.OrderOut,
    status_code=status.HTTP_201_CREATED,
    tags=["orders"],
)
def create_order(data: s.OrderCreate, db: DB):
    return crud.create_order(db, data)


@router.get("/orders/{order_id}", response_model=s.OrderOut, tags=["orders"])
def get_order(order_id: int, db: DB):
    return crud.get_order(db, order_id)


@router.patch("/orders/{order_id}", response_model=s.OrderOut, tags=["orders"])
@router.put("/orders/{order_id}", response_model=s.OrderOut, tags=["orders"])
def update_order(order_id: int, data: s.OrderUpdate, db: DB):
    return crud.update_order_status(db, order_id, data)


@router.delete("/orders/{order_id}", status_code=status.HTTP_204_NO_CONTENT, tags=["orders"])
def delete_order(order_id: int, db: DB) -> Response:
    crud.delete_order(db, order_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)
