"""Optional demo data: `python -m app.seed` (idempotent: skips if customers exist)."""

import random
from datetime import UTC, datetime, timedelta
from decimal import Decimal

from sqlalchemy import func, select

from app.db import SessionLocal
from app.models import Category, Customer, Order, OrderItem, Product

COUNTRIES = ["France", "Germany", "Spain", "Italy", "Algeria", "Canada"]
FIRST = ["Amina", "Lucas", "Sofia", "Karim", "Emma", "Noah", "Lina", "Yanis", "Chloe", "Adam"]
LAST = ["Martin", "Bernard", "Dubois", "Haddad", "Rossi", "Garcia", "Muller", "Benali"]
CATEGORIES = ["Electronics", "Books", "Home", "Sports"]


def run() -> None:
    rnd = random.Random(42)
    with SessionLocal() as db:
        if db.scalar(select(func.count(Customer.id))):
            print("Seed skipped: data already present")
            return
        cats = [Category(name=n, description=f"{n} products") for n in CATEGORIES]
        db.add_all(cats)
        db.flush()
        products = [
            Product(
                name=f"{rnd.choice(['Pro', 'Lite', 'Max', 'Eco'])} {c.name} item {i}",
                sku=f"SKU-{c.id}-{i:03d}",
                price=Decimal(rnd.randint(5, 300)) + Decimal("0.99"),
                stock=rnd.randint(50, 500),
                category_id=c.id,
            )
            for c in cats
            for i in range(1, 6)
        ]
        db.add_all(products)
        customers = [
            Customer(
                first_name=rnd.choice(FIRST),
                last_name=rnd.choice(LAST),
                email=f"user{i}@example.com",
                country=rnd.choice(COUNTRIES),
            )
            for i in range(1, 31)
        ]
        db.add_all(customers)
        db.flush()
        now = datetime.now(UTC)
        for _ in range(80):
            order = Order(
                customer_id=rnd.choice(customers).id,
                status=rnd.choice(["pending", "paid", "paid", "shipped", "cancelled"]),
                created_at=now - timedelta(days=rnd.randint(0, 60)),
            )
            total = Decimal("0")
            for p in rnd.sample(products, rnd.randint(1, 4)):
                qty = rnd.randint(1, 3)
                order.items.append(OrderItem(product_id=p.id, quantity=qty, unit_price=p.price))
                total += p.price * qty
            order.total_amount = total
            db.add(order)
        db.commit()
        print("Seed complete: 4 categories, 20 products, 30 customers, 80 orders")


if __name__ == "__main__":
    run()
