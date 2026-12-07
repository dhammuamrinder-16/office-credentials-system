// FILE 3 (PART 1 OF 2) - Paste this first into: Sources/ContentView.swift
import SwiftUI

struct EmployeeRecord: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var username: String
    var password: String
    var createdAt: Date = Date()
}

class CredentialStore: ObservableObject {
    @Published var records: [EmployeeRecord] = [] {
        didSet { save() }
    }
    
    private let storageKey = "office_employee_credentials_v1"
    
    init() {
        load()
    }
    
    func addEmployee(username: String, password: String) -> Result<String, StoreError> {
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPass = password.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard !cleanUser.isEmpty, !cleanPass.isEmpty else {
            return .failure(.emptyFields)
        }
        
        let isDuplicate = records.contains {
            $0.username.caseInsensitiveCompare(cleanUser) == .orderedSame
        }
        
        if isDuplicate {
            return .failure(.duplicateUsername(cleanUser))
        }
        
        let newRecord = EmployeeRecord(username: cleanUser, password: cleanPass)
        records.insert(newRecord, at: 0)
        return .success("Saved credentials for \(cleanUser)")
    }
    
    func updateEmployee(id: UUID, newUsername: String, newPassword: String) -> Result<String, StoreError> {
        let cleanUser = newUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPass = newPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard !cleanUser.isEmpty, !cleanPass.isEmpty else {
            return .failure(.emptyFields)
        }
        
        let isDuplicate = records.contains {
            $0.id != id && $0.username.caseInsensitiveCompare(cleanUser) == .orderedSame
        }
        
        if isDuplicate {
            return .failure(.duplicateUsername(cleanUser))
        }
        
        if let index = records.firstIndex(where: { $0.id == id }) {
            records[index].username = cleanUser
            records[index].password = cleanPass
            return .success("Updated successfully")
        }
        return .failure(.notFound)
    }
    
    func deleteEmployee(at offsets: IndexSet) {
        records.remove(atOffsets: offsets)
    }
    
    private func save() {
        if let encoded = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
    
    private func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([EmployeeRecord].self, from: data) {
            records = decoded
        }
    }
}

enum StoreError: Error, LocalizedError {
    case emptyFields
    case duplicateUsername(String)
    case notFound
    
    var errorDescription: String? {
        switch self {
        case .emptyFields:
            return "Both username and password are required."
        case .duplicateUsername(let name):
            return "Duplicate entry! '\(name)' already exists."
        case .notFound:
            return "Employee record not found."
        }
    }
}
// FILE 3 (PART 2 OF 2) - Paste this right below Part 1 inside: Sources/ContentView.swift
struct ContentView: View {
    @StateObject private var store = CredentialStore()
    private let managerPIN = "1234"
    
    @State private var username = ""
    @State private var password = ""
    @State private var statusMessage = ""
    @State private var isError = false
    
    @State private var showManagerPrompt = false
    @State private var enteredPIN = ""
    @State private var pinError = ""
    @State private var isManagerUnlocked = false
    
    var body: some View {
        if isManagerUnlocked {
            ManagerDatabaseView(
                store: store,
                onLock: {
                    isManagerUnlocked = false
                    enteredPIN = ""
                }
            )
        } else {
            NavigationStack {
                VStack(spacing: 18) {
                    Image(systemName: "person.badge.key.fill")
                        .font(.system(size: 64))
                        .foregroundColor(.blue)
                        .padding(.top, 20)
                    
                    Text("Employee Credentials")
                        .font(.largeTitle)
                        .bold()
                    
                    Text("Enter your username and password below.")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    VStack(spacing: 12) {
                        TextField("Username", text: $username)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .autocorrectionDisabled()
                        
                        TextField("Password", text: $password)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .autocorrectionDisabled()
                    }
                    
                    if !statusMessage.isEmpty {
                        Text(statusMessage)
                            .foregroundColor(isError ? .red : .green)
                            .font(.callout)
                            .bold()
                            .multilineTextAlignment(.center)
                    }
                    
                    Button(action: submitEntry) {
                        Text("Save Credentials")
                            .bold()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    
                    Spacer()
                }
                .padding(24)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Manager") {
                            enteredPIN = ""
                            pinError = ""
                            showManagerPrompt = true
                        }
                    }
                }
                .sheet(isPresented: $showManagerPrompt) {
                    NavigationStack {
                        Form {
                            Section("Enter Manager PIN") {
                                SecureField("PIN (Default: 1234)", text: $enteredPIN)
                                    .keyboardType(.numberPad)
                                if !pinError.isEmpty {
                                    Text(pinError)
                                        .foregroundColor(.red)
                                        .font(.footnote)
                                }
                            }
                            Button("Unlock Database") {
                                if enteredPIN == managerPIN {
                                    showManagerPrompt = false
                                    isManagerUnlocked = true
                                } else {
                                    pinError = "Incorrect PIN"
                                }
                            }
                        }
                        .navigationTitle("Manager Access")
                        .toolbar {
                            Button("Cancel") { showManagerPrompt = false }
                        }
                    }
                    .presentationDetents([.medium])
                }
            }
        }
    }
    
    private func submitEntry() {
        switch store.addEmployee(username: username, password: password) {
        case .success(let msg):
            statusMessage = msg
            isError = false
            username = ""
            password = ""
        case .failure(let err):
            statusMessage = err.localizedDescription
            isError = true
        }
    }
}

struct ManagerDatabaseView: View {
    @ObservedObject var store: CredentialStore
    let onLock: () -> Void
    
    @State private var searchText = ""
    @State private var editingRecord: EmployeeRecord?
    @State private var editUsername = ""
    @State private var editPassword = ""
    @State private var editError = ""
    
    var filteredRecords: [EmployeeRecord] {
        if searchText.isEmpty { return store.records }
        return store.records.filter {
            $0.username.localizedCaseInsensitiveContains(searchText)
        }
    }
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(filteredRecords) { record in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("User: \(record.username)")
                                .font(.headline)
                            Text("Pass: \(record.password)")
                                .font(.subheadline)
                                .foregroundColor(.blue)
                        }
                        Spacer()
                        Button("Edit / Reset") {
                            editingRecord = record
                            editUsername = record.username
                            editPassword = record.password
                            editError = ""
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .onDelete(perform: store.deleteEmployee)
            }
            .searchable(text: $searchText, prompt: "Search username")
            .navigationTitle("Database (\(store.records.count))")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Lock", role: .destructive, action: onLock)
                }
            }
            .sheet(item: $editingRecord) { record in
                NavigationStack {
                    Form {
                        Section("Update Credentials") {
                            TextField("Username", text: $editUsername)
                                .autocapitalization(.none)
                                .autocorrectionDisabled()
                            TextField("Password", text: $editPassword)
                                .autocapitalization(.none)
                                .autocorrectionDisabled()
                            if !editError.isEmpty {
                                Text(editError)
                                    .foregroundColor(.red)
                                    .font(.footnote)
                            }
                        }
                        Button("Save Changes") {
                            switch store.updateEmployee(
                                id: record.id,
                                newUsername: editUsername,
                                newPassword: editPassword
                            ) {
                            case .success:
                                editingRecord = nil
                            case .failure(let err):
                                editError = err.localizedDescription
                            }
                        }
                    }
                    .navigationTitle("Edit Employee")
                    .toolbar {
                        Button("Cancel") { editingRecord = nil }
                    }
                }
                .presentationDetents([.medium])
            }
        }
    }
}
