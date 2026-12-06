"""Read-only demonstrations of different ways to query PostgreSQL from Python."""

import pandas as pd
import streamlit as st
from sqlalchemy import text

import db
from auth import require_password

st.set_page_config(page_title="Query examples", page_icon="🧪", layout="wide")
st.title("🧪 How to query PostgreSQL from Python")
if not require_password():
    st.stop()
st.caption("These are fixed, safe examples. No free-form SQL is accepted on this page.")

st.header("1. Raw SQL through SQLAlchemy")
code1 = '''with engine.connect() as conn:
    rows = conn.execute(text("SELECT COUNT(*) FROM orders")).scalar_one()'''
st.code(code1, language="python")
with db.get_engine().connect() as conn:
    st.write("Result:", conn.execute(text("SELECT COUNT(*) FROM orders")).scalar_one())

st.header("2. Pandas read_sql")
st.code('pd.read_sql(text("SELECT * FROM customers LIMIT 10"), conn)', language="python")
st.dataframe(db.query_df("SELECT * FROM customers ORDER BY id LIMIT 10"), hide_index=True)

st.header("3. Parameterized query (safe against SQL injection)")
st.code(
    'pd.read_sql(text("SELECT * FROM products WHERE price >= :min ORDER BY price"), '
    'conn, params={"min": 50})',
    language="python",
)
min_price = st.slider("Minimum price", 0, 300, 50)
st.dataframe(
    db.query_df(
        "SELECT id, name, sku, price, stock FROM products WHERE price >= :m ORDER BY price LIMIT 50",
        {"m": min_price},
    ),
    hide_index=True,
)

st.header("4. Aggregation by day")
st.code(
    """SELECT DATE(created_at) AS order_date, COUNT(*) AS total_orders
FROM orders GROUP BY DATE(created_at) ORDER BY order_date;""",
    language="sql",
)
daily: pd.DataFrame = db.query_df(
    """SELECT DATE(created_at) AS order_date, COUNT(*) AS total_orders
       FROM orders GROUP BY DATE(created_at) ORDER BY order_date"""
)
st.dataframe(daily, hide_index=True)

st.header("5. JOIN: revenue per customer")
st.dataframe(
    db.query_df(
        """SELECT c.email, COUNT(o.id) AS orders, COALESCE(SUM(o.total_amount),0) AS spent
           FROM customers c LEFT JOIN orders o ON o.customer_id = c.id
           GROUP BY c.email ORDER BY spent DESC LIMIT 10"""
    ),
    hide_index=True,
)
