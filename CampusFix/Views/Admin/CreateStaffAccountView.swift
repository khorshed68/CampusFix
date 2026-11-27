//
//  CreateUserAccountView.swift
//  CampusFix
//
//  Trusted provisioning: admin can create Student, Staff, and Admin accounts.
//  The admin stays logged in (see AuthService.createAccountForAnotherUser).
//

import SwiftUI

struct CreateUserAccountView: View {
    let role: Role
    @ObservedObject var viewModel: UserManagementViewModel
    let actor: AppUser?

    @EnvironmentObject private var authViewModel: AuthViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var email = ""
    @State private var idValue = ""
    @State private var temporaryPassword = ""

    init(role: Role = .staff, viewModel: UserManagementViewModel, actor: AppUser? = nil) {
        self.role = role
        self.viewModel = viewModel
        self.actor = actor
    }

    private var infoText: String {
        switch role {
        case .student:
            return "New accounts get the Student role. Share the temporary password with the student privately; they can log in immediately."
        case .staff:
            return "New accounts get the Maintenance Staff role. Share the temporary password with the staff member privately; they can log in immediately."
        case .admin:
            return "New accounts get full Administrator privileges. Share the temporary password with the administrator privately; they can log in immediately."
        }
    }

    private var emailLabel: String {
        switch role {
        case .student: return "Student Email"
        case .staff:   return "Work Email"
        case .admin:   return "Admin Email"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(infoText, systemImage: "info.circle.fill")
                        .font(.footnote)
                        .foregroundStyle(AppTheme.textSecondary)

                    AppTextField(title: "Full Name", iconName: "person.fill", text: $name,
                                 capitalization: .words, contentType: .name)
                    AppTextField(title: emailLabel, iconName: "envelope.fill", text: $email,
                                 keyboard: .emailAddress, capitalization: .never)
                    AppTextField(title: role.idFieldLabel, iconName: "number", text: $idValue,
                                 keyboard: .asciiCapable, capitalization: .characters)
                    AppTextField(title: "Temporary Password", iconName: "key.fill", text: $temporaryPassword,
                                 isSecure: true, contentType: .newPassword)

                    if let error = viewModel.errorMessage {
                        MessageBanner(message: error) { viewModel.errorMessage = nil }
                    }

                    PrimaryButton(title: "Create \(role.displayName) Account", iconName: "person.badge.plus",
                                  isLoading: viewModel.isWorking) {
                        hideKeyboard()
                        Task {
                            let currentActor = actor ?? authViewModel.currentUser
                            let created = await viewModel.createUserAccount(role: role,
                                                                            name: name,
                                                                            email: email,
                                                                            idValue: idValue,
                                                                            password: temporaryPassword,
                                                                            by: currentActor)
                            if created { dismiss() }
                        }
                    }
                }
                .cardStyle(padding: 20)
                .padding(AppTheme.padding)
            }
            .background(AppTheme.background.ignoresSafeArea())
            .navigationTitle("New \(role.displayName) Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear { viewModel.errorMessage = nil }
            .interactiveDismissDisabled(viewModel.isWorking)
        }
    }
}

typealias CreateStaffAccountView = CreateUserAccountView

