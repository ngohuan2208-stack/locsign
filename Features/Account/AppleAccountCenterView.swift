import SwiftUI

/// Apple Account Center — multi-account architecture, secure sign-in form,
/// 2FA verification entry, Free App Slots dashboard, and redacted auth history.
/// Never fabricates login success or sends credentials to unconfirmed endpoints.
public struct AppleAccountCenterView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @State private var email = ""
    @State private var password = ""
    @State private var twoFactorCode = ""
    @State private var authState: AuthenticationState = .signedOut
    @State private var isSubmitting = false
    @State private var statusBanner: String?
    @State private var errorBanner: String?
    @State private var authHistory: [AuthenticationHistoryEntry] = []
    @State private var selectedTier: AppleAccountTier = .freePersonal

    public init() {}

    public var body: some View {
        ZStack {
            LocSignBackdrop()

            ScrollView {
                VStack(spacing: LocSignTheme.standardSpacing) {
                    heroHeader
                    slotOverviewCard
                    signInCard
                    if authState == .awaitingTwoFactor {
                        twoFactorCard
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    NavigationLink {
                        AnisetteCenterView()
                    } label: {
                        GlassCard {
                            HStack {
                                Image(systemName: "network.badge.shield.half.filled")
                                    .font(.title3)
                                    .foregroundColor(LocSignTheme.accentSecondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Anisette Center")
                                        .font(.headline)
                                        .foregroundColor(LocSignTheme.textPrimary)
                                    Text("Configure verified HTTPS endpoints & health checks")
                                        .font(.caption)
                                        .foregroundColor(LocSignTheme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundColor(LocSignTheme.textSecondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)

                    historyCard
                }
                .padding(LocSignTheme.standardSpacing)
            }
        }
        .navigationTitle("Account Center")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            authState = await environment.accountService.currentAuthenticationState()
        }
    }

    private var heroHeader: some View {
        GlassCard {
            HStack(spacing: 14) {
                LocSignAssets.Heroes.accountAuth
                    .resizable()
                    .scaledToFill()
                    .frame(width: 68, height: 68)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Apple Account Center")
                        .font(.headline)
                        .foregroundColor(LocSignTheme.textPrimary)
                    Text("Multi-account isolation • Keychain backed")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                    StatusBadge(
                        title: authState.displayTitle,
                        color: {
                            switch authState {
                            case .signedIn: return LocSignTheme.statusSuccess
                            case .signedOut: return LocSignTheme.statusNeutral
                            case .awaitingTwoFactor, .authenticating: return LocSignTheme.statusWarning
                            case .expired, .unavailable: return LocSignTheme.statusError
                            }
                        }()
                    )
                }
                Spacer()
            }
        }
    }

    private var slotOverviewCard: some View {
        let summary = AppSlotCalculator.calculate(
            account: nil,
            apps: [],
            trackedAppIDCount: 0,
            includeLocSignSelfSlot: true
        )
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    AppSlotGauge(used: summary.usedAppSlots, limit: summary.policy.maxActiveAppSlots)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(selectedTier.rawValue.uppercased())
                            .font(.caption2.weight(.bold))
                            .foregroundColor(LocSignTheme.accentSecondary)
                        Text(summary.availableAppSlots.map { "\($0) slot(s) available" } ?? "No fixed slot limit")
                            .font(.headline)
                            .foregroundColor(LocSignTheme.textPrimary)
                        Text("Local estimate only — includes LocSign self-slot until verified with Apple.")
                            .font(.caption2)
                            .foregroundColor(LocSignTheme.textSecondary)
                    }
                    Spacer()
                }
                if let maxIDs = summary.policy.maxAppIDsPerWindow {
                    UsageProgressBar(used: summary.trackedAppIDsUsed, limit: maxIDs, label: "Tracked App IDs (7-day window)")
                }
            }
        }
    }

    private var signInCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                if case let .signedIn(accountEmail) = authState {
                    HStack(spacing: 10) {
                        LocSignPulseDot(isActive: true, size: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Active Apple Account")
                                .font(LocSignTypography.sectionHeader)
                                .foregroundColor(LocSignTheme.textPrimary)
                            Text(accountEmail)
                                .font(.caption)
                                .foregroundColor(LocSignTheme.accentSecondary)
                        }
                        Spacer()
                    }
                    Button("Sign Out", role: .destructive) {
                        Task { await signOut() }
                    }
                    .buttonStyle(.bordered)
                    .frame(maxWidth: .infinity)
                } else {
                    Text("Sign In")
                        .font(LocSignTypography.sectionHeader)
                        .foregroundColor(LocSignTheme.textPrimary)

                    Picker("Account Type", selection: $selectedTier) {
                        Text("Free").tag(AppleAccountTier.freePersonal)
                        Text("Paid").tag(AppleAccountTier.paidDeveloper)
                    }
                    .pickerStyle(.segmented)

                    TextField("Apple ID / Email", text: $email)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.emailAddress)
                        .padding(12)
                        .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                        .cornerRadius(LocSignTheme.cornerRadiusSmall)

                    SecureField("Password (never logged or stored plaintext)", text: $password)
                        .padding(12)
                        .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                        .cornerRadius(LocSignTheme.cornerRadiusSmall)

                    if let errorBanner {
                        Text(errorBanner)
                            .font(.caption)
                            .foregroundColor(LocSignTheme.statusWarning)
                    }
                    if let statusBanner {
                        Text(statusBanner)
                            .font(.caption)
                            .foregroundColor(LocSignTheme.accentSecondary)
                    }

                    HStack(spacing: 10) {
                        Button {
                            Task { await attemptSignIn() }
                        } label: {
                            HStack {
                                if isSubmitting { ProgressView().tint(.white) }
                                Text("Sign In")
                                    .fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LocSignTheme.accent)
                        .disabled(isSubmitting || email.trimmingCharacters(in: .whitespaces).isEmpty || password.isEmpty)

                        Button("Sign Out", role: .destructive) {
                            Task { await signOut() }
                        }
                        .buttonStyle(.bordered)
                    }
                }

                Text("LocSign uses your local GSA SRP-6a client with HTTPS Anisette v3 and encrypted Keychain storage.")
                    .font(.caption2)
                    .foregroundColor(LocSignTheme.textSecondary)
            }
        }
    }

    private var twoFactorCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Two-Factor Authentication")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                Text("Enter the 6-digit verification code sent to your trusted device.")
                    .font(.caption)
                    .foregroundColor(LocSignTheme.textSecondary)

                TextField("6-digit code", text: $twoFactorCode)
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numberPad)
                    .padding(10)
                    .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                    .cornerRadius(LocSignTheme.cornerRadiusSmall)
                    .onChange(of: twoFactorCode) { newValue in
                        let digits = newValue.filter(\.isNumber)
                        if digits.count > 6 {
                            twoFactorCode = String(digits.prefix(6))
                        } else if digits != newValue {
                            twoFactorCode = digits
                        }
                    }

                HStack(spacing: 10) {
                    Button("Verify") {
                        Task { await attemptTwoFactor() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocSignTheme.accent)
                    .disabled(twoFactorCode.count < 6)

                    Button("Resend") {
                        Task {
                            do {
                                try await environment.twoFactorService.requestResendCode()
                                statusBanner = "Requested a new verification code."
                            } catch {
                                errorBanner = error.localizedDescription
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(LocSignTheme.accentSecondary)

                    Button("Cancel", role: .cancel) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            authState = .signedOut
                            twoFactorCode = ""
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }

    private var historyCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Authentication History")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)
                if authHistory.isEmpty {
                    Text("No authentication events recorded yet.")
                        .font(.caption)
                        .foregroundColor(LocSignTheme.textSecondary)
                } else {
                    ForEach(authHistory) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(item.outcome)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(LocSignTheme.textPrimary)
                                Spacer()
                                Text(item.timestamp.locSignShortDateTime)
                                    .font(.caption2)
                                    .foregroundColor(LocSignTheme.textSecondary)
                            }
                            Text(item.detail)
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private func attemptSignIn() async {
        errorBanner = nil
        statusBanner = nil
        isSubmitting = true
        defer {
            password = "" // Immediately clear from view memory after attempt
            isSubmitting = false
        }
        do {
            authState = try await environment.accountService.signIn(appleID: email, password: password)
            statusBanner = "Authenticated successfully."
        } catch {
            errorBanner = error.localizedDescription
            authHistory.insert(
                AuthenticationHistoryEntry(
                    accountIdentifier: email,
                    outcome: "Unavailable",
                    detail: error.localizedDescription
                ),
                at: 0
            )
        }
    }

    private func attemptTwoFactor() async {
        errorBanner = nil
        defer { twoFactorCode = "" }
        do {
            authState = try await environment.twoFactorService.submitVerificationCode(twoFactorCode)
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func signOut() async {
        do {
            try await environment.accountService.signOut()
            authState = .signedOut
            statusBanner = "Local session cleared from Keychain."
            errorBanner = nil
        } catch {
            errorBanner = error.localizedDescription
        }
    }
}
