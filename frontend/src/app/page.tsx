"use client";

import { api } from "@/lib/api";
import { useAsync } from "@/lib/useAsync";
import { ErrorBox, Loading, money } from "@/components/ui";

export default function OverviewPage() {
  const { data, loading, error, reload } = useAsync(() => api.overview(), []);

  return (
    <>
      <h2>Overview</h2>
      {loading && !data && <Loading />}
      {error && <ErrorBox message={error} onRetry={reload} />}
      {data && (
        <div className="cards">
          <div className="card">
            <div className="label">Customers</div>
            <div className="value">{data.customers}</div>
          </div>
          <div className="card">
            <div className="label">Products</div>
            <div className="value">{data.products}</div>
          </div>
          <div className="card">
            <div className="label">Orders</div>
            <div className="value">{data.orders}</div>
          </div>
          <div className="card">
            <div className="label">Revenue (paid + shipped)</div>
            <div className="value">{money(data.revenue)}</div>
          </div>
        </div>
      )}
      <p style={{ marginTop: 24, color: "var(--muted)" }}>
        Records created here are stored in PostgreSQL and visible in the{" "}
        <a href="/dashboard/" style={{ color: "var(--primary)" }}>
          Streamlit analytics dashboard
        </a>
        .
      </p>
    </>
  );
}
