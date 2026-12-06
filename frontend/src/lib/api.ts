/**
 * Centralised API client. Every HTTP call in the app goes through `request`.
 * NEXT_PUBLIC_API_URL defaults to "/api" (same origin, routed by Nginx or the
 * Next.js rewrite), so no CORS setup is needed in normal use.
 */
import type {
  Category,
  Customer,
  CustomerInput,
  Order,
  OrderInput,
  OrderStatus,
  Overview,
  Page,
  Product,
  ProductInput,
} from "./types";

const BASE = process.env.NEXT_PUBLIC_API_URL ?? "/api";

export class ApiError extends Error {
  constructor(
    public status: number,
    message: string,
  ) {
    super(message);
  }
}

export function buildQuery(params: Record<string, string | number | undefined | null>): string {
  const q = new URLSearchParams();
  for (const [k, v] of Object.entries(params)) {
    if (v !== undefined && v !== null && v !== "") q.set(k, String(v));
  }
  const s = q.toString();
  return s ? `?${s}` : "";
}

function messageFromDetail(detail: unknown): string {
  if (typeof detail === "string") return detail;
  if (Array.isArray(detail)) {
    return detail
      .map((d: { loc?: unknown[]; msg?: string }) => `${d.loc?.slice(1).join(".") ?? ""}: ${d.msg ?? ""}`)
      .join("; ");
  }
  return "Unexpected error";
}

async function request<T>(path: string, init?: RequestInit): Promise<T> {
  const res = await fetch(`${BASE}${path}`, {
    ...init,
    headers: { "Content-Type": "application/json", ...(init?.headers ?? {}) },
    cache: "no-store",
  });
  if (res.status === 204) return undefined as T;
  const body = await res.json().catch(() => null);
  if (!res.ok) throw new ApiError(res.status, messageFromDetail(body?.detail));
  return body as T;
}

const json = (method: string, data: unknown): RequestInit => ({
  method,
  body: JSON.stringify(data),
});

export const api = {
  overview: () => request<Overview>("/stats/overview"),

  categories: () => request<Category[]>("/categories"),

  customers: {
    list: (p: { page: number; page_size: number; search?: string; country?: string }) =>
      request<Page<Customer>>(`/customers${buildQuery(p)}`),
    create: (d: CustomerInput) => request<Customer>("/customers", json("POST", d)),
    update: (id: number, d: Partial<CustomerInput>) =>
      request<Customer>(`/customers/${id}`, json("PATCH", d)),
    remove: (id: number) => request<void>(`/customers/${id}`, { method: "DELETE" }),
  },

  products: {
    list: (p: {
      page: number;
      page_size: number;
      search?: string;
      category_id?: number;
      min_price?: number;
      max_price?: number;
    }) => request<Page<Product>>(`/products${buildQuery(p)}`),
    create: (d: ProductInput) => request<Product>("/products", json("POST", d)),
    update: (id: number, d: Partial<ProductInput>) =>
      request<Product>(`/products/${id}`, json("PATCH", d)),
    remove: (id: number) => request<void>(`/products/${id}`, { method: "DELETE" }),
  },

  orders: {
    list: (p: { page: number; page_size: number; status?: string; customer_id?: number }) =>
      request<Page<Order>>(`/orders${buildQuery(p)}`),
    create: (d: OrderInput) => request<Order>("/orders", json("POST", d)),
    setStatus: (id: number, status: OrderStatus) =>
      request<Order>(`/orders/${id}`, json("PATCH", { status })),
    remove: (id: number) => request<void>(`/orders/${id}`, { method: "DELETE" }),
  },
};
