import sqlite3
from flask import Flask, request, jsonify
from werkzeug.security import generate_password_hash, check_password_hash

app = Flask(__name__)
MANAGER_API_KEY = "OFFICE_MASTER_KEY_2026"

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
            password_hash TEXT NOT NULL,
            role TEXT NOT NULL DEFAULT 'employee'
        )
    """)
    # Auto-create default manager account if database is empty
    existing = conn.execute("SELECT id FROM employees WHERE username = 'admin'").fetchone()
    if not existing:
        conn.execute(
            "INSERT INTO employees (username, password_hash, role) VALUES (?, ?, ?)",
            ("admin", generate_password_hash("admin123"), "manager")
        )
    conn.commit()
    conn.close()

def is_manager():
    return request.headers.get("X-API-Key") == MANAGER_API_KEY

# --- LOGIN FOR BOTH EMPLOYEES AND MANAGERS ---
@app.route("/api/login", methods=["POST"])
def login():
    data = request.get_json()
    username = data.get("username", "").strip()
    password = data.get("password", "")

    conn = get_db()
    user = conn.execute("SELECT * FROM employees WHERE username = ?", (username,)).fetchone()
    conn.close()

    if user and check_password_hash(user["password_hash"], password):
        return jsonify({
            "username": user["username"],
            "role": user["role"],
            "api_key": MANAGER_API_KEY if user["role"] == "manager" else ""
        }), 200
    return jsonify({"error": "Invalid username or password"}), 401

# --- EMPLOYEE SELF PASSWORD CHANGE ---
@app.route("/api/change-password", methods=["POST"])
def change_password():
    data = request.get_json()
    username = data.get("username", "").strip()
    old_password = data.get("old_password", "")
    new_password = data.get("new_password", "")

    conn = get_db()
    user = conn.execute("SELECT * FROM employees WHERE username = ?", (username,)).fetchone()

    if not user or not check_password_hash(user["password_hash"], old_password):
        conn.close()
        return jsonify({"error": "Current password is wrong"}), 401

    conn.execute(
        "UPDATE employees SET password_hash = ? WHERE id = ?",
        (generate_password_hash(new_password), user["id"])
    )
    conn.commit()
    conn.close()
    return jsonify({"message": "Password changed!"}), 200

# --- MANAGER: GET ALL EMPLOYEES ---
@app.route("/api/employees", methods=["GET"])
def get_employees():
    if not is_manager():
        return jsonify({"error": "Unauthorized"}), 403
    conn = get_db()
    rows = conn.execute("SELECT id, username, role FROM employees ORDER BY id DESC").fetchall()
    conn.close()
    return jsonify([dict(row) for row in rows])

# --- MANAGER: ADD NEW EMPLOYEE (BLOCKS DUPLICATES) ---
@app.route("/api/employees", methods=["POST"])
def add_employee():
    if not is_manager():
        return jsonify({"error": "Unauthorized"}), 403
    data = request.get_json()
    username = data.get("username", "").strip()
    password = data.get("password", "")
    role = data.get("role", "employee")

    if not username or not password:
        return jsonify({"error": "Both fields required"}), 400

    conn = get_db()
    try:
        conn.execute(
            "INSERT INTO employees (username, password_hash, role) VALUES (?, ?, ?)",
            (username, generate_password_hash(password), role)
        )
        conn.commit()
        return jsonify({"message": f"Added {username}"}), 201
    except sqlite3.IntegrityError:
        return jsonify({"error": f"Duplicate! '{username}' already exists."}), 409
    finally:
        conn.close()

# --- MANAGER: EDIT USERNAME OR RESET PASSWORD ---
@app.route("/api/employees/<int:emp_id>", methods=["PUT"])
def update_employee(emp_id):
    if not is_manager():
        return jsonify({"error": "Unauthorized"}), 403
    data = request.get_json()
    new_username = data.get("username", "").strip()
    new_password = data.get("password", "")

    conn = get_db()
    try:
        if new_username and new_password:
            conn.execute(
                "UPDATE employees SET username = ?, password_hash = ? WHERE id = ?",
                (new_username, generate_password_hash(new_password), emp_id)
            )
        elif new_username:
            conn.execute("UPDATE employees SET username = ? WHERE id = ?", (new_username, emp_id))
        elif new_password:
            conn.execute("UPDATE employees SET password_hash = ? WHERE id = ?", (generate_password_hash(new_password), emp_id))
        conn.commit()
        return jsonify({"message": "Updated!"}), 200
    except sqlite3.IntegrityError:
        return jsonify({"error": "That username is already taken!"}), 409
    finally:
        conn.close()

# --- MANAGER: DELETE EMPLOYEE ---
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
