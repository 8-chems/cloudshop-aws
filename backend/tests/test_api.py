"""End-to-end API tests covering the full data lifecycle."""

CUSTOMER = {
    "first_name": "Ada",
    "last_name": "Lovelace",
    "email": "ada@example.com",
    "country": "France",
}


def make_product(client, sku="SKU-1", price="10.50", stock=5):
    r = client.post(
        "/api/products", json={"name": "Widget", "sku": sku, "price": price, "stock": stock}
    )
    assert r.status_code == 201, r.text
    return r.json()


def test_health(client):
    r = client.get("/api/health")
    assert r.status_code == 200
    assert r.json() == {"status": "ok", "database": "up"}


def test_customer_crud_and_pagination(client):
    r = client.post("/api/customers", json=CUSTOMER)
    assert r.status_code == 201
    cid = r.json()["id"]

    assert client.get(f"/api/customers/{cid}").json()["email"] == "ada@example.com"

    r = client.patch(f"/api/customers/{cid}", json={"country": "Spain"})
    assert r.status_code == 200 and r.json()["country"] == "Spain"

    page = client.get("/api/customers", params={"search": "lovelace", "page_size": 5}).json()
    assert page["total"] == 1 and page["page_size"] == 5
    assert client.get("/api/customers", params={"country": "Nowhere"}).json()["total"] == 0

    assert client.delete(f"/api/customers/{cid}").status_code == 204
    assert client.get(f"/api/customers/{cid}").status_code == 404


def test_customer_validation_and_conflict(client):
    bad = client.post("/api/customers", json={**CUSTOMER, "email": "not-an-email"})
    assert bad.status_code == 422
    assert client.post("/api/customers", json=CUSTOMER).status_code == 201
    assert client.post("/api/customers", json=CUSTOMER).status_code == 409


def test_product_filters(client):
    cat = client.post("/api/categories", json={"name": "Tools"}).json()
    client.post(
        "/api/products",
        json={"name": "Hammer", "sku": "H-1", "price": "20", "category_id": cat["id"]},
    )
    make_product(client, sku="W-1", price="5")
    assert client.get("/api/products", params={"category_id": cat["id"]}).json()["total"] == 1
    assert client.get("/api/products", params={"min_price": 10}).json()["total"] == 1
    assert client.get("/api/products", params={"search": "widget"}).json()["total"] == 1
    bad = client.post("/api/products", json={"name": "X", "sku": "X", "price": "-1"})
    assert bad.status_code == 422


def test_order_lifecycle_and_stock(client):
    cid = client.post("/api/customers", json=CUSTOMER).json()["id"]
    product = make_product(client, stock=5)

    r = client.post(
        "/api/orders",
        json={"customer_id": cid, "items": [{"product_id": product["id"], "quantity": 2}]},
    )
    assert r.status_code == 201, r.text
    order = r.json()
    assert float(order["total_amount"]) == 21.0
    assert client.get(f"/api/products/{product['id']}").json()["stock"] == 3

    too_many = client.post(
        "/api/orders",
        json={"customer_id": cid, "items": [{"product_id": product["id"], "quantity": 99}]},
    )
    assert too_many.status_code == 422

    r = client.patch(f"/api/orders/{order['id']}", json={"status": "cancelled"})
    assert r.status_code == 200
    assert client.get(f"/api/products/{product['id']}").json()["stock"] == 5
    reopen = client.patch(f"/api/orders/{order['id']}", json={"status": "paid"})
    assert reopen.status_code == 422

    assert client.get("/api/orders", params={"status": "cancelled"}).json()["total"] == 1


def test_overview_counts_revenue_for_paid_orders(client):
    cid = client.post("/api/customers", json=CUSTOMER).json()["id"]
    p = make_product(client, price="10.00", stock=10)
    o = client.post(
        "/api/orders",
        json={"customer_id": cid, "items": [{"product_id": p["id"], "quantity": 3}]},
    ).json()
    client.patch(f"/api/orders/{o['id']}", json={"status": "paid"})
    stats = client.get("/api/stats/overview").json()
    assert stats["customers"] == 1 and stats["products"] == 1 and stats["orders"] == 1
    assert float(stats["revenue"]) == 30.0


def test_admin_db_info_requires_key(client):
    assert client.get("/api/admin/db-info").status_code == 403
    r = client.get("/api/admin/db-info", headers={"X-API-Key": "test-key"})
    assert r.status_code == 200
    tables = {t["table"] for t in r.json()}
    assert {"customers", "products", "orders", "order_items", "categories"} <= tables
