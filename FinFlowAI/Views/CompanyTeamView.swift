import SwiftUI

public struct CompanyTeamView: View {
    @EnvironmentObject var store: FinanceStore
    
    @State private var inviteEmail: String = ""
    @State private var inviteRole: CompanyRole = .worker
    @State private var isSubmitting = false
    @State private var feedbackMessage: String? = nil
    @State private var isErrorFeedback = false
    @State private var showingInviteAlert = false
    @State private var inviteAlertMessage = ""
    @State private var teamAlertTitle = "No se pudo invitar"
    @State private var copiedCode = false
    
    public init() {}
    
    private var assignableRoles: [CompanyRole] {
        store.profile.companyRole.isAdmin ? [.supervisor, .worker] : [.worker]
    }
    
    public var body: some View {
        List {
            // MARK: - Información de Empresa y Código
            Section(header: Text("Tu Empresa")) {
                HStack {
                    Text("Nombre")
                    Spacer()
                    Text(store.profile.companyName.isEmpty ? "Empresa" : store.profile.companyName)
                        .fontWeight(.semibold)
                }
                
                HStack {
                    Text("Tu Rol")
                    Spacer()
                    Label(store.profile.companyRole.rawValue, systemImage: store.profile.companyRole.iconName)
                        .font(.caption)
                        .fontWeight(.bold)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.indigo.opacity(0.12))
                        .foregroundColor(.indigo)
                        .clipShape(Capsule())
                }
                
                if let code = store.profile.companyInviteCode, !code.isEmpty {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Código de Invitación")
                                .font(.subheadline)
                            Text("Compártelo con tus trabajadores o subjefes")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button(action: {
                            UIPasteboard.general.string = code
                            copiedCode = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                                copiedCode = false
                            }
                        }) {
                            HStack(spacing: 4) {
                                Text(copiedCode ? "Copiado" : code)
                                    .fontWeight(.bold)
                                Image(systemName: copiedCode ? "checkmark" : "doc.on.doc")
                            }
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.indigo)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                        }
                    }
                    
                    ShareLink(
                        item: "Únete a nuestra empresa \(store.profile.companyName) en FinFlow AI con el código: \(code)",
                        subject: Text("Invitación a FinFlow AI")
                    ) {
                        Label("Compartir Código por WhatsApp / Correo", systemImage: "square.and.arrow.up")
                            .font(.subheadline)
                            .foregroundColor(.indigo)
                    }
                }
            }
            
            // MARK: - Invitar Miembro (Solo Jefe / Subjefe)
            if store.profile.companyRole.canManageTeam {
                Section(
                    header: Text("Invitar Colaborador"),
                    footer: Text("El colaborador debe usar un correo nuevo sin cuenta previa en FinFlow AI. Al registrarse con ese correo, se vinculará automáticamente con su rol asignado.")
                ) {
                    TextField("Correo del colaborador", text: $inviteEmail)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    
                    Picker("Rol asignado", selection: $inviteRole) {
                        ForEach(assignableRoles) { role in
                            Text(role.rawValue).tag(role)
                        }
                    }
                    
                    Button(action: sendInvitation) {
                        HStack {
                            if isSubmitting {
                                ProgressView()
                            } else {
                                Image(systemName: "person.badge.plus")
                            }
                            Text("Enviar Invitación")
                                .fontWeight(.semibold)
                        }
                    }
                    .disabled(!inviteEmail.contains("@") || isSubmitting)
                    
                    if let msg = feedbackMessage {
                        Text(msg)
                            .font(.caption)
                            .foregroundColor(isErrorFeedback ? .red : .green)
                    }
                }
            }
            
            // MARK: - Lista de Miembros
            Section(header: HStack {
                Text("Equipo (\(store.companyMembers.count))")
                Spacer()
                if store.isSyncingCompanyTeam {
                    ProgressView()
                }
            }) {
                if store.companyMembers.isEmpty {
                    Text("Aún no hay miembros sincronizados.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(store.companyMembers) { member in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(member.email)
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                HStack(spacing: 6) {
                                    Text(member.role.rawValue)
                                        .font(.caption2)
                                        .foregroundColor(.indigo)
                                    Text("•")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                    Text(member.status == "active" ? "Activo" : "Pendiente")
                                        .font(.caption2)
                                        .foregroundColor(member.status == "active" ? .green : .orange)
                                }
                            }
                            
                            Spacer()
                            
                            if store.profile.companyRole.isAdmin &&
                                member.email.lowercased() != (store.authUserEmail ?? "").lowercased() {
                                Menu {
                                    Button("Hacer Subjefe / Supervisor") {
                                        changeRole(memberId: member.id, role: .supervisor)
                                    }
                                    Button("Hacer Trabajador") {
                                        changeRole(memberId: member.id, role: .worker)
                                    }
                                    Button("Eliminar del equipo", role: .destructive) {
                                        removeMember(memberId: member.id)
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                        .foregroundColor(.indigo)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("Equipo de Empresa")
        .onAppear {
            store.loadCompanyMembers()
        }
        .refreshable {
            store.loadCompanyMembers()
        }
        .alert(teamAlertTitle, isPresented: $showingInviteAlert) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text(inviteAlertMessage)
        }
    }
    
    private func sendInvitation() {
        isSubmitting = true
        feedbackMessage = nil
        Task {
            do {
                try await store.inviteCompanyMember(email: inviteEmail, role: inviteRole)
                await MainActor.run {
                    feedbackMessage = "Invitación registrada para \(inviteEmail) como \(inviteRole.rawValue)."
                    isErrorFeedback = false
                    inviteEmail = ""
                }
            } catch {
                await MainActor.run {
                    feedbackMessage = error.localizedDescription
                    isErrorFeedback = true
                    teamAlertTitle = "No se pudo invitar"
                    inviteAlertMessage = error.localizedDescription
                    showingInviteAlert = true
                }
            }
            await MainActor.run { isSubmitting = false }
        }
    }
    
    private func changeRole(memberId: String, role: CompanyRole) {
        Task {
            do {
                try await store.updateCompanyMemberRole(memberId: memberId, role: role)
            } catch {
                await MainActor.run {
                    teamAlertTitle = "No se pudo cambiar el rol"
                    inviteAlertMessage = error.localizedDescription
                    showingInviteAlert = true
                }
            }
        }
    }
    
    private func removeMember(memberId: String) {
        Task {
            do {
                try await store.removeCompanyMember(memberId: memberId)
            } catch {
                await MainActor.run {
                    teamAlertTitle = "No se pudo eliminar al miembro"
                    inviteAlertMessage = error.localizedDescription
                    showingInviteAlert = true
                }
            }
        }
    }
}
