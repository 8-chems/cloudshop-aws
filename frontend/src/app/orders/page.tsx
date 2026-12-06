"use client";

import { useState } from "react";

import { ErrorBox, Field, Loading, Modal, Pagination, money } from "@/components/ui";
import { api } from "@/lib/api";
import type { Customer, Order, OrderStatus, Product } from "@/lib/types";
import { useAsync } from "@/lib/useAsync";

const PAGE_SIZE = 10;
const STATUSES: OrderStatus[] = ["pending", "paid", "shipped", "cancelled"];

export default function OrdersPage() {
  const [page, setPage] = useState(1);
  const [status, setStatus] = useState("");
  const [creating, setCreating] = useState(false);
  const [actionError, setActionError] = useState<string | null>(null);

  const { data, loading, error, reload } = useAsync(
    () => api.orders.list({ page, page_size: PAGE_SIZE, status }),
    [page, status],
  );

  async function changeStatus(o: Order, s: OrderStatus) {
    setActionError(null);
    try {
      await api.orders.setStatus(o.id, s);
      await reload();
    } catch (e) {
      setActionError(e instanceof Error ? e.message : "Update failed");
    }
  }

  async function remove(o: Order) {
    if (!confirm(`Delete order #${o.id}?`)) return;
    setActionError(null);
    try {
      await api.orders.remove(o.id);
      await reload();
    } catch (e) {
      setActionError(e instanceof Error ? e.message : "Delete failed");
    }
  }

  return (
    <>
      <h2>Orders</h2>
      <div className="toolbar">
        <select
          value={status}
          onChange={(e) => {
            setPage(1);
            setStatus(e.target.value);
          }}
        >
          <option value="">All statuses</option>
          {STATUSES.map((s) => (
            <option key={s}>{s}</option>
          ))}
        </select>
        <span className="spacer" />
        <button className="primary" onClick={() => setCreating(true)}>
          + New order
        </button>
      </div>

      {actionError && <ErrorBox message={actionError} />}
      {error && <ErrorBox message={error} onRetry={reload} />}
      {loading && !data && <Loading />}

      {data && (
        <>
          <div className="table-wrap">
            {data.items.length === 0 ? (
              <div className="empty">No orders found.</div>
            ) : (
              <table>
                <thead>
                  <tr>
                    <th>#</th>
                    <th>Customer</th>
                    <th>Items</th>
                    <th>Total</th>
                    <th>Status</th>
                    <th>Date</th>
                    <th />
                  </tr>
                </thead>
                <tbody>
                  {data.items.map((o) => (
                    <tr key={o.id}>
                      <td>{o.id}</td>
                      <td>#{o.customer_id}</td>
                      <td>{o.items.reduce((n, i) => n + i.quantity, 0)}</td>
                      <td>{money(o.total_amount)}</td>
                      <td>
                        <span className={`badge ${o.status}`}>{o.status}</span>
                      </td>
                      <td>{new Date(o.created_at).toLocaleDateString()}</td>
                      <td className="actions">
                        <select
                          value={o.status}
                          onChange={(e) => changeStatus(o, e.target.value as OrderStatus)}
                        >
                          {STATUSES.map((s) => (
                            <option key={s}>{s}</option>
                          ))}
                        </select>
                        <button className="danger" onClick={() => remove(o)}>
                          Delete
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            )}
          </div>
          <Pagination page={page} pageSize={PAGE_SIZE} total={data.total} onChange={setPage} />
        </>
      )}

      {creating && (
        <OrderForm
          onClose={() => setCreating(false)}
          onSaved={async () => {
            setCreating(false);
            await reload();
          }}
        />
      )}
    </>
  );
}

function OrderForm({ onClose, onSaved }: { onClose: () => void; onSaved: () => Promise<void> }) {
  const customers = useAsync(() => api.customers.list({ page: 1, page_size: 100 }), []);
  const products = useAsync(() => api.products.list({ page: 1, page_size: 100 }), []);
  const [customerId, setCustomerId] = useState("");
  const [lines, setLines] = useState<{ product_id: string; quantity: string }[]>([
    { product_id: "", quantity: "1" },
  ]);
  const [serverError, setServerError] = useState<string | null>(null);
  const [formError, setFormError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  const customerList: Customer[] = customers.data?.items ?? [];
  const productList: Product[] = products.data?.items ?? [];

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setFormError(null);
    const items = lines
      .filter((l) => l.product_id)
      .map((l) => ({ product_id: Number(l.product_id), quantity: Number(l.quantity) }));
    if (!customerId) return setFormError("Select a customer");
    if (items.length === 0) return setFormError("Add at least one product");
    if (items.some((i) => !Number.isInteger(i.quantity) || i.quantity < 1))
      return setFormError("Quantities must be whole numbers ≥ 1");
    if (new Set(items.map((i) => i.product_id)).size !== items.length)
      return setFormError("Each product can only appear once");

    setSaving(true);
    setServerError(null);
    try {
      await api.orders.create({ customer_id: Number(customerId), items });
      await onSaved();
    } catch (err) {
      setServerError(err instanceof Error ? err.message : "Save failed");
      setSaving(false);
    }
  }

  return (
    <Modal title="New order" onClose={onClose}>
      <form onSubmit={submit} noValidate>
        {(serverError || formError) && <ErrorBox message={(serverError ?? formError) as string} />}
        <Field label="Customer">
          <select value={customerId} onChange={(e) => setCustomerId(e.target.value)}>
            <option value="">Select…</option>
            {customerList.map((c) => (
              <option key={c.id} value={c.id}>
                {c.first_name} {c.last_name} ({c.email})
              </option>
            ))}
          </select>
        </Field>
        <Field label="Items">
          {lines.map((l, idx) => (
            <div className="line" key={idx}>
              <select
                value={l.product_id}
                onChange={(e) =>
                  setLines(lines.map((x, i) => (i === idx ? { ...x, product_id: e.target.value } : x)))
                }
              >
                <option value="">Product…</option>
                {productList.map((p) => (
                  <option key={p.id} value={p.id}>
                    {p.name} — {money(p.price)} (stock {p.stock})
                  </option>
                ))}
              </select>
              <input
                type="number"
                min="1"
                value={l.quantity}
                onChange={(e) =>
                  setLines(lines.map((x, i) => (i === idx ? { ...x, quantity: e.target.value } : x)))
                }
              />
              {lines.length > 1 && (
                <button type="button" onClick={() => setLines(lines.filter((_, i) => i !== idx))}>
                  ✕
                </button>
              )}
            </div>
          ))}
          <button
            type="button"
            onClick={() => setLines([...lines, { product_id: "", quantity: "1" }])}
          >
            + Add line
          </button>
        </Field>
        <div className="modal-actions">
          <button type="button" onClick={onClose}>
            Cancel
          </button>
          <button className="primary" disabled={saving}>
            {saving ? "Saving…" : "Create order"}
          </button>
        </div>
      </form>
    </Modal>
  );
}
