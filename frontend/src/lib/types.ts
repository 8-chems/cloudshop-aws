export interface Page<T> {
  items: T[];
  total: number;
  page: number;
  page_size: number;
}

export interface Category {
  id: number;
  name: string;
  description: string | null;
}

export interface Customer {
  id: number;
  first_name: string;
  last_name: string;
  email: string;
  phone: string | null;
  country: string | null;
  created_at: string;
}

export type CustomerInput = Omit<Customer, "id" | "created_at">;

export interface Product {
  id: number;
  name: string;
  sku: string;
  description: string | null;
  price: string; // Decimal serialised as string by FastAPI
  stock: number;
  category_id: number | null;
  created_at: string;
}

export interface ProductInput {
  name: string;
  sku: string;
  description: string | null;
  price: number;
  stock: number;
  category_id: number | null;
}

export type OrderStatus = "pending" | "paid" | "shipped" | "cancelled";

export interface OrderItem {
  id: number;
  product_id: number;
  quantity: number;
  unit_price: string;
}

export interface Order {
  id: number;
  customer_id: number;
  status: OrderStatus;
  total_amount: string;
  created_at: string;
  items: OrderItem[];
}

export interface OrderInput {
  customer_id: number;
  items: { product_id: number; quantity: number }[];
}

export interface Overview {
  customers: number;
  products: number;
  orders: number;
  revenue: string;
}
