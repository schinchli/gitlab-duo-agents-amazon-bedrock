import sqlite3

import pytest

from app import app


@pytest.fixture
def client(tmp_path):
    path = tmp_path / "orders.db"
    connection = sqlite3.connect(path)
    connection.execute("CREATE TABLE orders (id INTEGER PRIMARY KEY, customer TEXT, total_cents INTEGER)")
    connection.executemany(
        "INSERT INTO orders (customer, total_cents) VALUES (?, ?)",
        [("asha", 1250), ("asha", 900), ("ravi", 4300)],
    )
    connection.commit()
    connection.close()
    app.config.update(TESTING=True, DATABASE=str(path))
    return app.test_client()


def test_health(client):
    assert client.get("/health").get_json() == {"status": "ok"}


def test_lists_only_the_orders_of_one_customer(client):
    orders = client.get("/orders?customer=asha").get_json()
    assert [order["total_cents"] for order in orders] == [1250, 900]


def test_unknown_customer_has_no_orders(client):
    assert client.get("/orders?customer=nobody").get_json() == []
