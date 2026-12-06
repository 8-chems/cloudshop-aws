"""Password gate applied to every dashboard page (fail closed)."""

import hmac
import os

import streamlit as st


def require_password() -> bool:
    """Return True when the visitor may see protected pages.

    The password comes from DASHBOARD_PASSWORD. If it is not set the
    dashboard stays locked: we fail closed instead of open.
    """
    expected = os.environ.get("DASHBOARD_PASSWORD", "")
    if not expected:
        st.warning("Dashboard locked: DASHBOARD_PASSWORD is not set.")
        return False
    if st.session_state.get("dash_ok"):
        return True
    pwd = st.text_input("Dashboard password", type="password")
    if pwd:
        if hmac.compare_digest(pwd.encode(), expected.encode()):
            st.session_state["dash_ok"] = True
            st.rerun()
        else:
            st.error("Wrong password")
    return False
