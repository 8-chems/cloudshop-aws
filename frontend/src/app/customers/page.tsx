"use client";

import { useState } from "react";

import { ErrorBox, Field, Loading, Modal, Pagination } from "@/components/ui";
import { api } from "@/lib/api";
import type { Customer, CustomerInput } from "@/lib/types";
import { useAsync } from "@/lib/useAsync";

const PAGE_SIZE = 10;
const EMPTY: CustomerInput = {
  first_name: "",
  last_name: "",
  email: "",
  phone: null,
  country: null,
};

function validate(f: CustomerInput): Record<string, string> {
  const e: Record<string, string> = {};
  if (!f.first_name.trim()) e.first_name = "Required";
  if (!f.last_name.trim()) e.last_name = "Required";
  if (!/^\S+@\S+\.\S+$/.test(f.email)) e.email = "Enter a valid email";
  return e;
}

export default function CustomersPage() {
  const [page, setPage] = useState(1);
  const [search, setSearch] = useState("");
  const [country, setCountry] = useState("");
  const [editing, setEditing] = useState<Customer | "new" | null>(null);
  const [actionError, setActionError] = useState<string | null>(null);

  const { data, loading, error, reload } = useAsync(
    () => api.customers.list({ page, page_size: PAGE_SIZE, search, country }),
    [page, search, country],
  );

  async function remove(c: Customer) {
    if (!confirm(`Delete ${c.first_name} ${c.last_name}?`)) return;
    setActionError(null);
    try {
      await api.customers.remove(c.id);
      await reload();
    } catch (e) {
      setActionError(e instanceof Error ? e.message : "Delete failed");
    }
  }

  return (
    <>
      <h2>Customers</h2>
      <div className="toolbar">
        <input
          placeholder="Search name or email…"
          value={search}
          onChange={(e) => {
            setPage(1);
            setSearch(e.target.value);
          }}
        />
        <input
          placeholder="Country"
          value={country}
          onChange={(e) => {
            setPage(1);
            setCountry(e.target.value);
          }}
        />
        <span className="spacer" />
        <button className="primary" onClick={() => setEditing("new")}>
          + New customer
        </button>
      </div>

      {actionError && <ErrorBox message={actionError} />}
      {error && <ErrorBox message={error} onRetry={reload} />}
      {loading && !data && <Loading />}

      {data && (
        <>
          <div className="table-wrap">
            {data.items.length === 0 ? (
              <div className="empty">No customers found.</div>
            ) : (
              <table>
                <thead>
                  <tr>
                    <th>ID</th>
                    <th>Name</th>
                    <th>Email</th>
                    <th>Country</th>
                    <th>Created</th>
                    <th />
                  </tr>
                </thead>
                <tbody>
                  {data.items.map((c) => (
                    <tr key={c.id}>
                      <td>{c.id}</td>
                      <td>
                        {c.first_name} {c.last_name}
                      </td>
                      <td>{c.email}</td>
                      <td>{c.country ?? "—"}</td>
                      <td>{new Date(c.created_at).toLocaleDateString()}</td>
                      <td className="actions">
                        <button onClick={() => setEditing(c)}>Edit</button>
                        <button className="danger" onClick={() => remove(c)}>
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
        <CustomerForm
          initial={editing === "new" ? null : editing}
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

function CustomerForm({
  initial,
  onClose,
  onSaved,
}: {
  initial: Customer | null;
  onClose: () => void;
  onSaved: () => Promise<void>;
}) {
  const [form, setForm] = useState<CustomerInput>(
    initial
      ? {
          first_name: initial.first_name,
          last_name: initial.last_name,
          email: initial.email,
          phone: initial.phone,
          country: initial.country,
        }
      : EMPTY,
  );
  const [errors, setErrors] = useState<Record<string, string>>({});
  const [serverError, setServerError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    const v = validate(form);
    setErrors(v);
    if (Object.keys(v).length) return;
    setSaving(true);
    setServerError(null);
    try {
      const payload = { ...form, phone: form.phone || null, country: form.country || null };
      if (initial) await api.customers.update(initial.id, payload);
      else await api.customers.create(payload);
      await onSaved();
    } catch (err) {
      setServerError(err instanceof Error ? err.message : "Save failed");
      setSaving(false);
    }
  }

  return (
    <Modal title={initial ? "Edit customer" : "New customer"} onClose={onClose}>
      <form onSubmit={submit} noValidate>
        {serverError && <ErrorBox message={serverError} />}
        <Field label="First name" error={errors.first_name}>
          <input
            value={form.first_name}
            onChange={(e) => setForm({ ...form, first_name: e.target.value })}
          />
        </Field>
        <Field label="Last name" error={errors.last_name}>
          <input
            value={form.last_name}
            onChange={(e) => setForm({ ...form, last_name: e.target.value })}
          />
        </Field>
        <Field label="Email" error={errors.email}>
          <input
            type="email"
            value={form.email}
            onChange={(e) => setForm({ ...form, email: e.target.value })}
          />
        </Field>
        <Field label="Phone">
          <input
            value={form.phone ?? ""}
            onChange={(e) => setForm({ ...form, phone: e.target.value })}
          />
        </Field>
        <Field label="Country">
          <input
            value={form.country ?? ""}
            onChange={(e) => setForm({ ...form, country: e.target.value })}
          />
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
