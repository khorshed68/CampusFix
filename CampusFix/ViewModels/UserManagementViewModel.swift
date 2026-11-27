//
//  UserManagementViewModel.swift
//  CampusFix
//
//  Admin-only account management:
//   - live list of all users
//   - create maintenance staff accounts (trusted, admin-only provisioning)
//   - change a user's role between Student and Maintenance Staff
//   - activate / deactivate accounts
//
//  Admin accounts themselves are NOT managed here: they are set in the
//  Firebase Console by the project owner, and the rules forbid changing them.
//

import Foundation
import FirebaseAuth
import FirebaseFirestore

@MainActor
final class UserManagementViewModel: ObservableObject {
    @Published private(set) var users: [AppUser] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?
    @Published var successMessage: String?

    private let firestoreService = FirestoreService()
    private let authService = AuthService()
    private var listener: ListenerRegistration?

    // MARK: - Listener

    func startListening() {
        guard listener == nil else { return }
        isLoading = users.isEmpty
        listener = firestoreService.listenToUsers { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                self.isLoading = false
                switch result {
                case .success(let users): self.users = users
                case .failure(let error): self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func stopListening() {
        listener?.remove()
        listener = nil
    }

    // MARK: - Queries

    func users(withRole role: Role?, matching search: String) -> [AppUser] {
        let search = search.trimmed.lowercased()
        return users.filter { user in
            (role == nil || user.role == role)
                && (search.isEmpty
                    || user.name.lowercased().contains(search)
                    || user.email.lowercased().contains(search)
                    || user.displayId.lowercased().contains(search))
        }
    }

    /// Staff who can receive new assignments.
    var activeStaff: [AppUser] {
        users.filter { $0.isStaff && $0.isAccountActive }
    }

    func count(of role: Role) -> Int {
        users.filter { $0.role == role }.count
    }

    // MARK: - Authorization helper

    private func authorize(_ actor: AppUser?) -> Bool {
        if let actor {
            guard actor.can(.manageUsers) else {
                errorMessage = "You do not have permission to manage users."
                return false
            }
            return true
        }
        // Fallback: verify an authenticated session exists
        guard Auth.auth().currentUser != nil else {
            errorMessage = "Please log in as an administrator first."
            return false
        }
        return true
    }

    /// Admins can't edit other admins or themselves from the app.
    func canEdit(_ user: AppUser, actor: AppUser?) -> Bool {
        guard let actor, actor.can(.manageUsers) else { return false }
        return !user.isAdmin && user.id != actor.id
    }

    // MARK: - Create user accounts (Student, Staff, Admin)

    func validateUserForm(role: Role, name: String, email: String, idValue: String, password: String) -> String? {
        if name.trimmed.count < 3 { return "Please enter a full name (at least 3 characters)." }
        if !email.trimmed.isValidEmail { return "Please enter a valid email address." }
        if idValue.trimmed.isEmpty { return "Please enter a \(role.idFieldLabel.lowercased())." }
        if idValue.trimmed.count < 3 { return "\(role.idFieldLabel) must be at least 3 characters." }
        if password.count < AppConstants.minPasswordLength {
            return "Temporary password must be at least \(AppConstants.minPasswordLength) characters."
        }
        return nil
    }

    /// Creates a new user account (student, staff, or admin) without logging the admin out.
    func createUserAccount(role: Role, name: String, email: String, idValue: String,
                           password: String, by actor: AppUser?) async -> Bool {
        errorMessage = nil
        successMessage = nil
        guard authorize(actor) else { return false }
        if let problem = validateUserForm(role: role, name: name, email: email, idValue: idValue, password: password) {
            errorMessage = problem
            return false
        }

        isWorking = true
        defer { isWorking = false }

        let profile: AppUser
        switch role {
        case .student:
            profile = AppUser(name: name.trimmed,
                              email: email.trimmed.lowercased(),
                              studentId: idValue.trimmed,
                              role: .student,
                              isActive: true)
        case .staff:
            profile = AppUser(name: name.trimmed,
                              email: email.trimmed.lowercased(),
                              staffId: idValue.trimmed,
                              role: .staff,
                              isActive: true)
        case .admin:
            profile = AppUser(name: name.trimmed,
                              email: email.trimmed.lowercased(),
                              adminId: idValue.trimmed,
                              role: .admin,
                              isActive: true)
        }

        let service = firestoreService
        do {
            try await authService.createAccountForAnotherUser(email: email.trimmed,
                                                              password: password) { newUserId in
                try await service.createUserProfile(profile, userId: newUserId)
            }
            successMessage = "\(role.displayName) account created for \(profile.name). Share the temporary password with them privately."
            return true
        } catch {
            if let fsError = error as? FirestoreServiceError, case .permissionDenied = fsError {
                errorMessage = "Firebase permission denied. Please publish the updated Security Rules in your Firebase Console (Firestore Database → Rules → Publish)."
            } else {
                errorMessage = error.localizedDescription
            }
            return false
        }
    }

    /// Legacy compatibility wrapper.
    func createStaffAccount(name: String, email: String, staffId: String,
                            password: String, by actor: AppUser?) async -> Bool {
        await createUserAccount(role: .staff, name: name, email: email, idValue: staffId, password: password, by: actor)
    }

    // MARK: - Change active state (role changing disabled)

    func updateActiveStatus(for user: AppUser, isActive: Bool, by actor: AppUser?) async -> Bool {
        errorMessage = nil
        successMessage = nil
        guard authorize(actor) else { return false }
        guard canEdit(user, actor: actor), let userId = user.id else {
            errorMessage = "You cannot deactivate your own account."
            return false
        }

        isWorking = true
        defer { isWorking = false }

        do {
            try await firestoreService.updateUserActiveStatus(userId: userId, isActive: isActive)
            successMessage = "\(user.name) is now \(isActive ? "active" : "deactivated")."
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }
}
