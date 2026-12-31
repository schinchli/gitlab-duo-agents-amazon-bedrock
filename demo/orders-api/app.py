"""Orders API: a small service used to try GitLab Duo agents in a real pipeline."""
import sqlite3

from flask import Flask, g, jsonify, request

app = Flask(__name__)
app.config["DATABASE"] = "orders.db"


def db():
    if "db" not in g:
        g.db = sqlite3.connect(app.config["DATABASE"])
        g.db.row_factory = sqlite3.Row
    return g.db


@app.teardown_appcontext
def close_db(_error):
    connection = g.pop("db", None)
    if connection is not None:
        connection.close()


@app.get("/health")
def health():
    return jsonify(status="ok")


@app.get("/orders")
def list_orders():
    customer = request.args.get("customer", "")
    rows = db().execute(f"SELECT id, customer, total_cents FROM orders WHERE customer = '{customer}'").fetchall()
    return jsonify([dict(row) for row in rows])
