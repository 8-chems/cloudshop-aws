"""Password-protected database inspection page (read-only, allow-listed)."""

import streamlit as st

import db
from auth import require_password

st.set_page_config(page_title="Database inspector", page_icon="🗄️", layout="wide")
st.title("🗄️ Database inspector")

if not require_password():
    st.stop()

st.subheader("Tables and record counts")
overview = db.table_overview()
st.dataframe(overview, hide_index=True)

table = st.selectbox("Inspect a table", overview["table"].tolist())
col1, col2 = st.columns(2)
with col1:
    st.markdown("**Schema**")
    st.dataframe(db.table_schema(table), hide_index=True)
with col2:
    st.markdown("**Most recent rows**")
    st.dataframe(db.recent_rows(table), hide_index=True)

st.subheader("Predefined diagnostic queries")
DIAGNOSTICS = {
    "Database size": "SELECT pg_size_pretty(pg_database_size(current_database())) AS size",
    "Table sizes": """SELECT relname AS table, pg_size_pretty(pg_total_relation_size(relid)) AS size
                      FROM pg_catalog.pg_statio_user_tables ORDER BY pg_total_relation_size(relid) DESC""",
    "Indexes": "SELECT tablename, indexname, indexdef FROM pg_indexes WHERE schemaname='public' ORDER BY 1,2",
    "Active connections": "SELECT state, COUNT(*) AS n FROM pg_stat_activity GROUP BY state",
}
choice = st.selectbox("Query", list(DIAGNOSTICS))
if st.button("Run"):
    st.code(DIAGNOSTICS[choice], language="sql")
    st.dataframe(db.query_df(DIAGNOSTICS[choice]), hide_index=True)
st.caption("Only the predefined queries above can run; arbitrary SQL is intentionally not exposed.")
