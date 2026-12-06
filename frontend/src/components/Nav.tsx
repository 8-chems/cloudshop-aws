"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";

const links = [
  { href: "/", label: "Overview" },
  { href: "/customers", label: "Customers" },
  { href: "/products", label: "Products" },
  { href: "/orders", label: "Orders" },
];

export default function Nav() {
  const path = usePathname();
  return (
    <nav className="sidebar">
      <h1>☁️ CloudShop</h1>
      {links.map((l) => (
        <Link
          key={l.href}
          href={l.href}
          className={path === l.href ? "active" : undefined}
        >
          {l.label}
        </Link>
      ))}
      <div className="ext">
        {/* Plain anchors: these routes are served by Nginx, not by Next.js */}
        <a href="/dashboard/">📊 Analytics (Streamlit)</a>
        <br />
        <a href="/api/docs">📘 API docs</a>
      </div>
    </nav>
  );
}
