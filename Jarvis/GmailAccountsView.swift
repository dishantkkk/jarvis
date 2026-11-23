import SwiftUI

struct GmailAccountsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var auth = GmailAuthManager.shared
    @State private var morningBriefingEnabled = UserDefaults.standard.bool(forKey: LocalAlertScheduler.morningBriefingEnabledKey)
    @State private var notificationMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        MemoryFactsView()
                    } label: {
                        Label("Saved facts", systemImage: "brain.head.profile")
                    }
                } header: {
                    Text("Jarvis")
                } footer: {
                    Text("Apple Notes and Google Keep don’t expose their libraries to Jarvis. Export a note from either app as PDF or text, then use Import PDF or text file in the chat menu.")
                }

                Section {
                    Toggle("Daily briefing at 8:00 AM", isOn: Binding(
                        get: { morningBriefingEnabled },
                        set: { isEnabled in
                            morningBriefingEnabled = isEnabled
                            Task {
                                notificationMessage = await LocalAlertScheduler.setMorningBriefingEnabled(isEnabled)
                                morningBriefingEnabled = UserDefaults.standard.bool(
                                    forKey: LocalAlertScheduler.morningBriefingEnabledKey
                                )
                            }
                        }
                    ))

                    if let notificationMessage {
                        Text(notificationMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Daily briefing")
                } footer: {
                    Text("At 8:00 AM, Jarvis sends a local notification. Tapping it opens Jarvis and runs the briefing while the app is open.")
                }

                Section("Connected accounts") {
                    if auth.accounts.isEmpty {
                        ContentUnavailableView(
                            "No Gmail accounts",
                            systemImage: "envelope",
                            description: Text("Add a Google account to let Jarvis read unread mail.")
                        )
                    } else {
                        ForEach(auth.accounts) { account in
                            accountRow(account)
                        }
                    }
                }

                Section {
                    Button {
                        Task {
                            await auth.addAccount()
                        }
                    } label: {
                        if auth.isAuthenticating {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("Signing in…")
                            }
                        } else {
                            Label("Add Account", systemImage: "plus")
                        }
                    }
                    .disabled(auth.isAuthenticating)
                } footer: {
                    Text("Jarvis requests read-only Gmail access. Refresh tokens are kept in this iPhone’s Keychain.")
                }
            }
            .navigationTitle("Gmail accounts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .alert(
            "Google Sign-In",
            isPresented: Binding(
                get: { auth.errorMessage != nil },
                set: { if !$0 { auth.errorMessage = nil } }
            )
        ) {
            Button("OK") {
                auth.errorMessage = nil
            }
        } message: {
            Text(auth.errorMessage ?? "Google sign-in failed.")
        }
    }

    @ViewBuilder
    private func accountRow(_ account: GmailAccount) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(account.email)
                .font(.body.weight(.medium))
                .textSelection(.enabled)

            HStack(spacing: 12) {
                if account.needsReauthentication {
                    Button("Sign in again") {
                        Task {
                            await auth.addAccount()
                        }
                    }
                    .disabled(auth.isAuthenticating)
                    .accessibilityHint("Reconnect this Gmail account")
                } else {
                    Label("Connected", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Remove", role: .destructive) {
                    auth.removeAccount(account)
                }
                .disabled(auth.isAuthenticating)
            }
        }
        .padding(.vertical, 4)
    }
}

struct MemoryFactsView: View {
    @State private var facts = MemoryFactStore.load()

    var body: some View {
        List {
            if facts.isEmpty {
                ContentUnavailableView(
                    "No saved facts",
                    systemImage: "brain.head.profile",
                    description: Text("Tell Jarvis to remember a preference, birthday, or other short fact.")
                )
            } else {
                Section {
                    ForEach(facts, id: \.self) { fact in
                        HStack(alignment: .top, spacing: 12) {
                            Text(fact)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button(role: .destructive) {
                                MemoryFactStore.remove(fact)
                                facts = MemoryFactStore.load()
                            } label: {
                                Image(systemName: "trash")
                            }
                            .labelStyle(.iconOnly)
                            .accessibilityLabel("Delete saved fact")
                        }
                        .padding(.vertical, 4)
                    }
                } footer: {
                    Text("These facts stay on this iPhone and are added to new Jarvis chat sessions.")
                }
            }
        }
        .navigationTitle("Saved facts")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            facts = MemoryFactStore.load()
        }
    }
}
