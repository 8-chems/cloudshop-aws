"use client";

import { useState } from "react";

import { ErrorBox, Field, Loading, Modal, Pagination, money } from "@/components/ui";
import { api } from "@/lib/api";
import type { Category, Product } from "@/lib/types";
import { useAsync } from "@/lib/useAsync";

const PAGE_SIZE = 10;

export default function ProductsPage() {
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState("");
  const [categoryId, setCategoryId] = useState("");
  const [editing, setEditing] = useState<Product | "new" | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);

  const cats = useAsync(() => api.categories(), []);
  const { data, loading, error, reload } = useAsync(
    () =>
      api.products.list({
        page,
        page_size: PAGE_SIZE,
        search,
        category_id: categoryId ? Number(categoryId) : undefined,
      }),
    [page, search, categoryId],
  );

  const catName = (id: number | null) => cats.data?.find((c) => c.id === id)?.name ?? "—";

  async function remove(p: Product) {
    if (!confirm(`Delete product ${p.name}?`)) return;
    setActionError(null);
    try {
      await api.products.remove(p.id);
      await reload();
    } catch (e) {
      setActionError(e instanceof Error ? e.message : "Delete failed");
    }
  }

  return (
    <>
      <h2>Products</h2>
      <div className="toolbar">
        <input
          placeholder="Search name or SKU…"
          value={search}
          onChange={(e) => {
            setPage(1);
            setSearch(e.target.value);
          }}
        />
        <select
          value={categoryId}
          onChange={(e) => {
            setPage(1);
            setCategoryId(e.target.value);
          }}
        >
          <option value="">All categories</option>
          {cats.data?.map((c) => (
            <option key={c.id} value={c.id}>
              {c.name}
            </option>
          ))}
        </select>
        <span className="spacer" />
        <button className="primary" onClick={() => setEditing("new")}>
          + New product
        </button>
      </div>

      {actionError && <ErrorBox message={actionError} />}
      {error && <ErrorBox message={error} onRetry={reload} />}
      {loading && !data && <Loading />}

      {data && (
        <>
          <div className="table-wrap">
            {data.items.length === 0 ? (
              <div className="empty">No products found.</div>
            ) : (
              <table>
                <thead>
                  <tr>
                    <th>SKU</th>
                    <th>Name</th>
                    <th>Category</th>
                    <th>Price</th>
                    <th>Stock</th>
                    <th />
                  </tr>
                </thead>
                <tbody>
                  {data.items.map((p) => (
                    <tr key={p.id}>
                      <td>{p.sku}</td>
                      <td>{p.name}</td>
                      <td>{catName(p.category_id)}</td>
                      <td>{money(p.price)}</td>
                      <td>{p.stock}</td>
                      <td className="actions">
                        <button onClick={() => setEditing(p)}>Edit</button>
                        <button className="danger" onClick={() => remove(p)}>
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

      {editing && (
        <ProductForm
          initial={editing === "new" ? null : editing}
          categories={cats.data ?? []}
          onClose={() => setEditing(null)}
          onSaved={async () => {
            setEditing(null);
            await reload();
          }}
        />
      )}
    </>
  );
}

function ProductForm({
  initial,
  categories,
  onClose,
  onSaved,
}: {
  initial: Product | null;
  categories: Category[];
  onClose: () => void;
  onSaved: () => Promise<void>;
}) {
  const [name, setName] = useState(initial?.name ?? "");
  const [sku, setSku] = useState(initial?.sku ?? "");
  const [price, setPrice] = useState(initial?.price ?? "");
  const [stock, setStock] = useState(String(initial?.stock ?? 0));
  const [categoryId, setCategoryId] = useState(String(initial?.category_id ?? ""));
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [serverError, setServerError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    const v: Record<string, string> = {};
    if (!name.trim()) v.name = "Required";
    if (!sku.trim()) v.sku = "Required";
    if (price === "" || Number.isNaN(Number(price)) || Number(price) < 0) v.price = "Price must be ≥ 0";
    if (!Number.isInteger(Number(stock)) || Number(stock) < 0) v.stock = "Stock must be a whole number ≥ 0";
    setErrors(v);
    if (Object.keys(v).length) return;

    setSaving(true);
    setServerError(null);
    const payload = {
      name,
      sku,
      description: initial?.description ?? null,
      price: Number(price),
      stock: Number(stock),
      category_id: categoryId ? Number(categoryId) : null,
    };
    try {
      if (initial) await api.products.update(initial.id, payload);
      else await api.products.create(payload);
      await onSaved();
    } catch (err) {
      setServerError(err instanceof Error ? err.message : "Save failed");
      setSaving(false);
    }
  }

  return (
    <Modal title={initial ? "Edit product" : "New product"} onClose={onClose}>
      <form onSubmit={submit} noValidate>
        {serverError && <ErrorBox message={serverError} />}
        <Field label="Name" error={errors.name}>
          <input value={name} onChange={(e) => setName(e.target.value)} />
        </Field>
        <Field label="SKU" error={errors.sku}>
          <input value={sku} onChange={(e) => setSku(e.target.value)} />
        </Field>
        <Field label="Price (EUR)" error={errors.price}>
          <input
            type="number"
            step="0.01"
            min="0"
            value={price}
            onChange={(e) => setPrice(e.target.value)}
          />
        </Field>
        <Field label="Stock" error={errors.stock}>
          <input
            type="number"
            min="0"
            value={stock}
            onChange={(e) => setStock(e.target.value)}
          />
        </Field>
        <Field label="Category">
          <select value={categoryId} onChange={(e) => setCategoryId(e.target.value)}>
            <option value="">— none —</option>
            {categories.map((c) => (
              <option key={c.id} value={c.id}>
                {c.name}
              </option>
            ))}
          </select>
        </Field>
        <div className="modal-actions">
          <button type="button" onClick={onClose}>
            Cancel
          </button>
          <button className="primary" disabled={saving}>
            {saving ? "Saving…" : "Save"}
          </button>
        </div>
      </form>
    </Modal>
  );
}
