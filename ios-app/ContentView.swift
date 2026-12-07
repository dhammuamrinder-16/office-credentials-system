import SwiftUI

struct Employee: Identifiable, Codable {
    let id: Int
    var username: String
    var password: String
}

struct ContentView: View {
    // REPLACE WITH YOUR WINDOWS LAPTOP'S IPv4 ADDRESS
    let serverURL = "http://192.168.1.45:5000"
    
    // Employee Input State
    @State private var username = ""
    @State private var password = ""
    @State private var statusMessage = ""
    @State private var isError = false
    
    // Manager Access State
    @State private var showManagerLogin = false
    @State private var managerSecretInput = ""
    @State private var managerLoginError = ""
    @State private var isManagerUnlocked = false
    @State private var activeManagerKey = ""
    
    var body: some View {
        if isManagerUnlocked {
            ManagerDatabaseView(
                serverURL: serverURL,
                managerKey: activeManagerKey,
                onLock: {
                    isManagerUnlocked = false
                    activeManagerKey = ""
                }
            )
        } else {
            NavigationStack {
                VStack(spacing: 18) {
                    Image(systemName: "person.badge.key.fill")
                        .font(.system(size: 65))
                        .foregroundColor(.blue)
                    
                    Text("Employee Setup")
                        .font(.largeTitle).bold()
                    
                    Text("Enter your desired username and password to register your device.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                    
                    TextField("Enter Username", text: $username)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                    
                    TextField("Enter Password", text: $password)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.none)
                        .autocorrectionDisabled()
                    
                    if !statusMessage.isEmpty {
                        Text(statusMessage)
                            .foregroundColor(isError ? .red : .green)
                            .font(.callout).bold()
                    }
                    
                    Button("Save Credentials") {
                        submitCredentials()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(maxWidth: .infinity)
                    
                    Spacer()
                }
                .padding(25)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Manager View") {
                            managerSecretInput = ""
                            managerLoginError = ""
                            showManagerLogin = true
                        }
                    }
                }
                .sheet(isPresented: $showManagerLogin) {
                    NavigationStack {
                        Form {
                            Section("Manager Authentication") {
                                SecureField("Enter Manager Password", text: $managerSecretInput)
                                if !managerLoginError.isEmpty {
                                    Text(managerLoginError).foregroundColor(.red)
                                }
                            }
                            Button("Unlock Database") {
                                verifyManager()
                            }
                        }
                        .navigationTitle("Manager Access")
                        .toolbar {
                            Button("Cancel") { showManagerLogin = false }
                        }
                    }
                    .presentationDetents([.medium])
                }
            }
        }
    }
    
    func submitCredentials() {
        guard let url = URL(string: "\(serverURL)/api/register") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "username": username,
            "password": password
        ])
        
        URLSession.shared.dataTask(with: req) { data, response, _ in
            DispatchQueue.main.async {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 500
                if code == 201 {
                    statusMessage = "Saved! Your credentials are registered."
                    isError = false
                    username = ""
                    password = ""
                } else if code == 409 {
                    statusMessage = "Error: '\(username)' is already taken! Pick another."
                    isError = true
                } else {
                    statusMessage = "Connection error. Check office Wi-Fi."
                    isError = true
                }
            }
        }.resume()
    }
    
    func verifyManager() {
        guard let url = URL(string: "\(serverURL)/api/manager-auth") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["secret": managerSecretInput])
        
        URLSession.shared.dataTask(with: req) { _, response, _ in
            DispatchQueue.main.async {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 500
                if code == 200 {
                    activeManagerKey = managerSecretInput
                    showManagerLogin = false
                    isManagerUnlocked = true
                } else {
                    managerLoginError = "Incorrect Manager Password"
                }
            }
        }.resume()
    }
}

// --- MANAGER DATABASE VIEW (Shows exact usernames & passwords) ---
struct ManagerDatabaseView: View {
    let serverURL: String
    let managerKey: String
    let onLock: () -> Void
    
    @State private var employees: [Employee] = []
    @State private var editingEmp: Employee?
    @State private var editUsername = ""
    @State private var editPassword = ""
    @State private var alertMsg = ""
    
    var body: some View {
        NavigationStack {
            VStack {
                if !alertMsg.isEmpty {
                    Text(alertMsg).foregroundColor(.red).font(.footnote).padding(.top, 5)
                }
                List {
                    ForEach(employees) { emp in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("User: \(emp.username)")
                                    .font(.headline)
                                Text("Pass: \(emp.password)")
                                    .font(.subheadline)
                                    .foregroundColor(.blue)
                            }
                            Spacer()
                            Button("Edit / Reset") {
                                editingEmp = emp
                                editUsername = emp.username
                                editPassword = emp.password
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .onDelete(perform: deleteEmployee)
                }
            }
            .navigationTitle("All Credentials (\(employees.count))")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Lock", role: .destructive, action: onLock)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: fetchEmployees) {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .onAppear(perform: fetchEmployees)
            .sheet(item: $editingEmp) { emp in
                NavigationStack {
                    Form {
                        Section("Edit Credentials") {
                            TextField("Username", text: $editUsername)
                                .autocapitalization(.none)
                            TextField("Password", text: $editPassword)
                                .autocapitalization(.none)
                        }
                        Button("Save Changes") {
                            updateEmployee(id: emp.id)
                        }
                    }
                    .navigationTitle("Reset User #\(emp.id)")
                    .toolbar {
                        Button("Cancel") { editingEmp = nil }
                    }
                }
                .presentationDetents([.medium])
            }
        }
    }
    
    func makeReq(url: URL, method: String, body: [String: Any]? = nil) -> URLRequest {
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue(managerKey, forHTTPHeaderField: "X-Manager-Key")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let body = body {
            r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        return r
    }
    
    func fetchEmployees() {
        guard let url = URL(string: "\(serverURL)/api/employees") else { return }
        URLSession.shared.dataTask(with: makeReq(url: url, method: "GET")) { data, _, _ in
            if let data = data, let list = try? JSONDecoder().decode([Employee].self, from: data) {
                DispatchQueue.main.async { employees = list }
            }

                                                                            }.resume()
}
func updateEmployee(id: Int) {
guard let url = URL(string: "(serverURL)/api/employees/(id)") else { return }
let body = ["username": editUsername, "password": editPassword]
URLSession.shared.dataTask(with: makeReq(url: url, method: "PUT", body: body)) { _, res, _ in
DispatchQueue.main.async {
let code = (res as? HTTPURLResponse)?.statusCode ?? 500
if code == 200 {
editingEmp = nil
alertMsg = ""
fetchEmployees()
} else {
alertMsg = "Duplicate username! Could not update."
}
}
}.resume()
}
func deleteEmployee(at offsets: IndexSet) {
for i in offsets {
guard let url = URL(string: "(serverURL)/api/employees/(employees[i].id)") else { continue }
URLSession.shared.dataTask(with: makeReq(url: url, method: "DELETE")) { _, _, _ in
DispatchQueue.main.async { fetchEmployees() }
}.resume()
}
}
}
