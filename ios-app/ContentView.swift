import SwiftUI

struct Employee: Identifiable, Codable {
    let id: Int
    var username: String
    var role: String
}

struct LoginResponse: Codable {
    let username: String
    let role: String
    let api_key: String
}

struct ContentView: View {
    // REPLACE WITH YOUR WINDOWS LAPTOP'S IPv4 ADDRESS
    let serverURL = "http://192.168.1.45:5000"
    
    // Session State
    @State private var isLoggedIn = false
    @State private var currentUsername = ""
    @State private var currentRole = ""
    @State private var apiKey = ""
    
    // Login Inputs
    @State private var loginUsername = ""
    @State private var loginPassword = ""
    @State private var loginError = ""
    
    var body: some View {
        if !isLoggedIn {
            loginView
        } else if currentRole == "manager" {
            ManagerDashboardView(
                serverURL: serverURL,
                apiKey: apiKey,
                managerName: currentUsername,
                onLogout: logout
            )
        } else {
            EmployeeDashboardView(
                serverURL: serverURL,
                username: currentUsername,
                onLogout: logout
            )
        }
    }
    
    var loginView: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: "building.2.crop.circle.fill")
                    .font(.system(size: 70))
                    .foregroundColor(.blue)
                
                Text("Office Portal")
                    .font(.largeTitle).bold()
                
                TextField("Username", text: $loginUsername)
                    .textFieldStyle(.roundedBorder)
                    .autocapitalization(.none)
                
                SecureField("Password", text: $loginPassword)
                    .textFieldStyle(.roundedBorder)
                
                if !loginError.isEmpty {
                    Text(loginError).foregroundColor(.red).font(.footnote)
                }
                
                Button("Sign In") { performLogin() }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
            }
            .padding(30)
        }
    }
    
    func performLogin() {
        guard let url = URL(string: "\(serverURL)/api/login") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "username": loginUsername,
            "password": loginPassword
        ])
        
        URLSession.shared.dataTask(with: req) { data, response, _ in
            DispatchQueue.main.async {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 500
                if code == 200, let data = data, let res = try? JSONDecoder().decode(LoginResponse.self, from: data) {
                    currentUsername = res.username
                    currentRole = res.role
                    apiKey = res.api_key
                    isLoggedIn = true
                    loginError = ""
                    loginPassword = ""
                } else {
                    loginError = "Invalid username or password"
                }
            }
        }.resume()
    }
    
    func logout() {
        isLoggedIn = false
        currentUsername = ""
        currentRole = ""
        apiKey = ""
    }
}

// --- MANAGER SCREEN ---
struct ManagerDashboardView: View {
    let serverURL: String
    let apiKey: String
    let managerName: String
    let onLogout: () -> Void
    
    @State private var employees: [Employee] = []
    @State private var newUsername = ""
    @State private var newPassword = ""
    @State private var newRole = "employee"
    @State private var statusMsg = ""
    @State private var isError = false
    
    @State private var editingEmp: Employee?
    @State private var editUsername = ""
    @State private var editPassword = ""
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                VStack(spacing: 8) {
                    TextField("New Employee Username", text: $newUsername)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.none)
                    SecureField("Assign Initial Password", text: $newPassword)
                        .textFieldStyle(.roundedBorder)
                    Picker("Role", selection: $newRole) {
                        Text("Employee").tag("employee")
                        Text("Manager").tag("manager")
                    }
                    .pickerStyle(.segmented)
                    
                    Button("Create Account") { addEmployee() }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(12)
                .padding(.horizontal)
                
                if !statusMsg.isEmpty {
                    Text(statusMsg)
                        .foregroundColor(isError ? .red : .green)
                        .font(.footnote).bold()
                }
                
                List {
                    ForEach(employees) { emp in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(emp.username).font(.headline)
                                Text(emp.role.capitalized).font(.caption).foregroundColor(.secondary)
                            }
                            Spacer()
                            Button("Edit / Reset") {
                                editingEmp = emp
                                editUsername = emp.username
                                editPassword = ""
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .onDelete(perform: deleteEmployee)
                }
            }
            .navigationTitle("Manager Admin")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Logout", role: .destructive, action: onLogout)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: fetchEmployees) { Image(systemName: "arrow.clockwise") }
                }
            }
            .onAppear(perform: fetchEmployees)
            .sheet(item: $editingEmp) { emp in
                NavigationStack {
                    Form {
                        Section("Reset Credentials") {
                            TextField("Username", text: $editUsername).autocapitalization(.none)
                            SecureField("New Password (optional)", text: $editPassword)
                        }
                        Button("Save Changes") { updateEmployee(id: emp.id) }
                    }
                    .navigationTitle("Edit \(emp.username)")
                    .toolbar { Button("Cancel") { editingEmp = nil } }
                }
                .presentationDetents([.medium])
            }
        }
    }
    
    func req(url: URL, method: String, body: [String: Any]? = nil) -> URLRequest {
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body = body { r.httpBody = try? JSONSerialization.data(withJSONObject: body) }
        return r
    }
    
    func fetchEmployees() {
        guard let url = URL(string: "\(serverURL)/api/employees") else { return }
        URLSession.shared.dataTask(with: req(url: url, method: "GET")) { data, _, _ in
            if let data = data, let list = try? JSONDecoder().decode([Employee].self, from: data) {
                DispatchQueue.main.async { employees = list }
            }
        }.resume()
    }
    
    func addEmployee() {
        guard let url = URL(string: "\(serverURL)/api/employees") else { return }
        let body = ["username": newUsername, "password": newPassword, "role": newRole]
        URLSession.shared.dataTask(with: req(url: url, method: "POST", body: body)) { _, res, _ in
            DispatchQueue.main.async {
                let code = (res as? HTTPURLResponse)?.statusCode ?? 500
                if code == 201 {
                    statusMsg = "Added \(newUsername)"
                    isError = false
                    newUsername = ""
                    newPassword = ""
                    fetchEmployees()
                } else {
                    statusMsg = code == 409 ? "Duplicate username!" : "Error creating user"
                    isError = true
                }
            }
        }.resume()
    }
    
    func updateEmployee(id: Int) {
        guard let url = URL(string: "\(serverURL)/api/employees/\(id)") else { return }
        let body = ["username": editUsername, "password": editPassword]
        URLSession.shared.dataTask(with: req(url: url, method: "PUT", body: body)) { _, res, _ in
            DispatchQueue.main.async {
                let code = (res as? HTTPURLResponse)?.statusCode ?? 500
                if code == 200 {
                    editingEmp = nil
                    statusMsg = "Updated!"
                    isError = false
                    fetchEmployees()
                } else {
                    statusMsg = "Username already exists!"
                    isError = true
                }
            }
        }.resume()
    }
    
    func deleteEmployee(at offsets: IndexSet) {
        for i in offsets {
            guard let url = URL(string: "\(serverURL)/api/employees/\(employees[i].id)") else { continue }

          URLSession.shared.dataTask(with: req(url: url, method: "DELETE")) { _, _, _ in
DispatchQueue.main.async { fetchEmployees() }
}.resume()
}
}
}
// --- EMPLOYEE SCREEN ---
struct EmployeeDashboardView: View {
let serverURL: String
let username: String
let onLogout: () -> Void
@State private var oldPassword = ""
@State private var newPassword = ""
@State private var message = ""
@State private var isError = false
var body: some View {
NavigationStack {
Form {
Section("Account Status") {
Text("Logged in as: (username)").bold()
Text("Status: Active Office Device").foregroundColor(.green)
}
Section("Change My Password") {
SecureField("Current Password", text: $oldPassword)
SecureField("New Password", text: $newPassword)
Button("Update Password") { changePassword() }
}
if !message.isEmpty {
Text(message).foregroundColor(isError ? .red : .green)
}
}
.navigationTitle("Employee Portal")
.toolbar {
Button("Logout", role: .destructive, action: onLogout)
}
}
}
func changePassword() {
guard let url = URL(string: "(serverURL)/api/change-password") else { return }
var req = URLRequest(url: url)
req.httpMethod = "POST"
req.setValue("application/json", forHTTPHeaderField: "Content-Type")
req.httpBody = try? JSONSerialization.data(withJSONObject: [
"username": username,
"old_password": oldPassword,
"new_password": newPassword
])
URLSession.shared.dataTask(with: req) { _, res, _ in
DispatchQueue.main.async {
let code = (res as? HTTPURLResponse)?.statusCode ?? 500
if code == 200 {
message = "Password updated!"
isError = false
oldPassword = ""
newPassword = ""
} else {
message = "Current password is incorrect"
isError = true
}
}
}.resume()
}
}
