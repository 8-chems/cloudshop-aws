"""CloudShop analytics dashboard (Streamlit entrypoint = Overview page)."""

from datetime import date, timedelta

import plotly.express as px
import streamlit as st

import db
from auth import require_password

st.set_page_config(page_title="CloudShop Analytics", page_icon="📊", layout="wide")
st.title("📊 CloudShop Analytics")

if not require_password():
    st.stop()

with st.sidebar:
    st.header("Filters")
    default_start = date.today() - timedelta(days=60)
    rng = st.date_input("Date range", (default_start, date.today()))
    statuses = st.multiselect(
        "Order status",
        ["pending", "paid", "shipped", "cancelled"],
        default=["pending", "paid", "shipped"],
    )
    if st.button("🔄 Refresh data"):
        st.cache_data.clear()
        st.rerun()

if not isinstance(rng, tuple) or len(rng) != 2:
    st.info("Select a start and an end date.")
    st.stop()
start, end = rng

try:
    k = db.kpis(start, end)
except Exception as exc:  # noqa: BLE001 - show a friendly message in the UI
    st.error(f"Cannot reach the database: {exc}")
    st.stop()

c1, c2, c3, c4 = st.columns(4)
c1.metric("Customers", f"{k['customers']:,}")
c2.metric("Products", f"{k['products']:,}")
c3.metric("Orders (period)", f"{k['orders']:,}")
c4.metric("Revenue (paid + shipped)", f"{k['revenue']:,.2f} €")

ot = db.orders_over_time(start, end, tuple(statuses or ["pending"]))
left, right = st.columns(2)
with left:
    st.subheader("Orders over time")
    if ot.empty:
        st.info("No orders in this period.")
    else:
        st.plotly_chart(px.bar(ot, x="order_date", y="total_orders"), width="stretch")
with right:
    st.subheader("Revenue over time")
    if ot.empty:
        st.info("No orders in this period.")
    else:
        st.plotly_chart(px.line(ot, x="order_date", y="revenue", markers=True),
                        width="stretch")

left, right = st.columns(2)
with left:
    st.subheader("Top-selling products")
    tp = db.top_products(start, end)
    if tp.empty:
        st.info("No sales in this period.")
    else:
        st.plotly_chart(
            px.bar(tp, x="units_sold", y="name", orientation="h").update_yaxes(autorange="reversed"),
            width="stretch",
        )
        st.dataframe(tp, width="stretch", hide_index=True)
with right:
    st.subheader("Customer distribution by country")
    cc = db.customers_by_country()
    if cc.empty:
        st.info("No customers yet. Create one in the web app!")
    else:
        st.plotly_chart(px.pie(cc, names="country", values="customers", hole=0.4),
                        width="stretch")

st.subheader("Customers (live from PostgreSQL)")
q = st.text_input("Search customers", "")
st.dataframe(db.customers_table(q), width="stretch", hide_index=True)
st.caption("Customers created in the Next.js app appear here after a refresh (30 s cache).")
