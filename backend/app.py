import sqlite3
from flask import Flask, request, jsonify

app = Flask(__name__)

# Manager PIN/Password to view and edit the database
MANAGER_SECRET = "admin123"

def get_db():
    conn = sqlite3.connect("employees.db")
    conn.row_factory = sqlite3.Row
    return conn

def init_db():
    conn = get_db()
    conn.execute("""
        CREATE TABLE IF NOT EXISTS employees (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            username TEXT UNIQUE NOT NULL,
            password TEXT NOT NULL
        )
    """)
    conn.commit()
    conn.close()

def is_manager():
    return request.headers.get("X-Manager-Key") == MANAGER_SECRET

# --- 1. EMPLOYEE SUBMITS THEIR CREDENTIALS (Open to all company iPhones) ---
@app.route("/api/register", methods=["POST"])
def register_employee():
    data = request.get_json()
    username = data.get("username", "").strip()
    password = data.get("password", "").strip()

    if not username or not password:
        return jsonify({"error": "Both username and password are required"}), 400

    conn = get_db()
    try:
        conn.execute(
            "INSERT INTO employees (username, password) VALUES (?, ?)",
            (username, password)
        )
        conn.commit()
        return jsonify({"message": f"Saved! Welcome, {username}."}), 201
    except sqlite3.IntegrityError:
        return jsonify({"error": f"Duplicate! '{username}' is already taken."}), 409
    finally:
        conn.close()

# --- 2. MANAGER VERIFIES ACCESS ---
@app.route("/api/manager-auth", methods=["POST"])
def manager_auth():
    data = request.get_json()
    if data.get("secret") == MANAGER_SECRET:
        return jsonify({"status": "ok"}), 200
    return jsonify({"error": "Wrong Manager Password"}), 401

# --- 3. MANAGER VIEWS ALL EXACT USERNAMES & PASSWORDS ---
@app.route("/api/employees", methods=["GET"])
def get_employees():
    if not is_manager():
        return jsonify({"error": "Unauthorized"}), 403
    conn = get_db()
    rows = conn.execute("SELECT id, username, password FROM employees ORDER BY id DESC").fetchall()
    conn.close()
    return jsonify([dict(row) for row in rows])

# --- 4. MANAGER EDITS USERNAME OR RESETS PASSWORD ---
@app.route("/api/employees/<int:emp_id>", methods=["PUT"])
def update_employee(emp_id):
    if not is_manager():
        return jsonify({"error": "Unauthorized"}), 403
    data = request.get_json()
    new_username = data.get("username", "").strip()
    new_password = data.get("password", "").strip()

    if not new_username or not new_password:
        return jsonify({"error": "Username and password cannot be empty"}), 400

    conn = get_db()
    try:
        conn.execute(
            "UPDATE employees SET username = ?, password = ? WHERE id = ?",
            (new_username, new_password, emp_id)
        )
        conn.commit()
        return jsonify({"message": "Updated!"}), 200
    except sqlite3.IntegrityError:
        return jsonify({"error": "That username is already taken!"}), 409
    finally:
        conn.close()

# --- 5. MANAGER DELETES ENTRY ---
@app.route("/api/employees/<int:emp_id>", methods=["DELETE"])
def delete_employee(emp_id):
    if not is_manager():
        return jsonify({"error": "Unauthorized"}), 403
    conn = get_db()
    conn.execute("DELETE FROM employees WHERE id = ?", (emp_id,))
    conn.commit()
    conn.close()
    return jsonify({"message": "Deleted"}), 200

if __name__ == "__main__":
    init_db()
    app.run(host="0.0.0.0", port=5000, debug=True)
