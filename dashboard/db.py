"""Database access for the dashboard: SQLAlchemy engine + parameterized queries."""

import os
from datetime import date

import pandas as pd
import streamlit as st
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.engine import Engine


@st.cache_resource
def get_engine() -> Engine:
    url = os.environ.get(
        "DATABASE_URL", "postgresql+psycopg://app_user:change_me@localhost:5432/app_db"
    )
    return create_engine(url, pool_pre_ping=True, pool_size=3)


def query_df(sql: str, params: dict | None = None) -> pd.DataFrame:
    """Run a *parameterized* SQL statement and return a DataFrame."""
    with get_engine().connect() as conn:
        return pd.read_sql(text(sql), conn, params=params or {})


@st.cache_data(ttl=30)
def kpis(start: date, end: date) -> dict:
    row = query_df(
        """
        SELECT
          (SELECT COUNT(*) FROM customers) AS customers,
          (SELECT COUNT(*) FROM products)  AS products,
          (SELECT COUNT(*) FROM orders
             WHERE created_at::date BETWEEN :s AND :e) AS orders,
          (SELECT COALESCE(SUM(total_amount), 0) FROM orders
             WHERE status IN ('paid','shipped')
               AND created_at::date BETWEEN :s AND :e) AS revenue
        """,
        {"s": start, "e": end},
    ).iloc[0]
    return {k: float(v) if k == "revenue" else int(v) for k, v in row.items()}


@st.cache_data(ttl=30)
def orders_over_time(start: date, end: date, statuses: tuple[str, ...]) -> pd.DataFrame:
    return query_df(
        """
        SELECT DATE(created_at) AS order_date,
               COUNT(*) AS total_orders,
               COALESCE(SUM(total_amount), 0) AS revenue
        FROM orders
        WHERE created_at::date BETWEEN :s AND :e
          AND status = ANY(:statuses)
        GROUP BY DATE(created_at)
        ORDER BY order_date
        """,
        {"s": start, "e": end, "statuses": list(statuses)},
    )


@st.cache_data(ttl=30)
def top_products(start: date, end: date, limit: int = 10) -> pd.DataFrame:
    return query_df(
        """
        SELECT p.name, p.sku,
               SUM(oi.quantity) AS units_sold,
               SUM(oi.quantity * oi.unit_price) AS revenue
        FROM order_items oi
        JOIN orders o   ON o.id = oi.order_id
        JOIN products p ON p.id = oi.product_id
        WHERE o.status <> 'cancelled'
          AND o.created_at::date BETWEEN :s AND :e
        GROUP BY p.id, p.name, p.sku
        ORDER BY units_sold DESC
        LIMIT :lim
        """,
        {"s": start, "e": end, "lim": limit},
    )


@st.cache_data(ttl=30)
def customers_by_country() -> pd.DataFrame:
    return query_df(
        """
        SELECT COALESCE(country, 'Unknown') AS country, COUNT(*) AS customers
        FROM customers GROUP BY 1 ORDER BY customers DESC
        """
    )


@st.cache_data(ttl=30)
def customers_table(search: str) -> pd.DataFrame:
    return query_df(
        """
        SELECT id, first_name, last_name, email, country, created_at
        FROM customers
        WHERE (:q = '' OR first_name ILIKE :like OR last_name ILIKE :like OR email ILIKE :like)
        ORDER BY id DESC LIMIT 500
        """,
        {"q": search, "like": f"%{search}%"},
    )


def table_overview() -> pd.DataFrame:
    """Names and exact row counts of all tables in the public schema."""
    insp = inspect(get_engine())
    rows = []
    with get_engine().connect() as conn:
        for name in sorted(insp.get_table_names()):
            # name comes from the inspector (not from the user)
            n = conn.execute(text(f'SELECT COUNT(*) FROM "{name}"')).scalar_one()
            rows.append({"table": name, "rows": n})
    return pd.DataFrame(rows)


def table_schema(table: str) -> pd.DataFrame:
    insp = inspect(get_engine())
    if table not in insp.get_table_names():
        raise ValueError("Unknown table")
    return pd.DataFrame(
        [
            {"column": c["name"], "type": str(c["type"]), "nullable": c["nullable"]}
            for c in insp.get_columns(table)
        ]
    )


def recent_rows(table: str, limit: int = 20) -> pd.DataFrame:
    insp = inspect(get_engine())
    if table not in insp.get_table_names():  # allow-list: table name is validated
        raise ValueError("Unknown table")
    return query_df(f'SELECT * FROM "{table}" ORDER BY 1 DESC LIMIT :lim', {"lim": limit})
