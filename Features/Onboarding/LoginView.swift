import SwiftUI

/// First-launch Welcome & Sign-In flow shown before the 4-tab shell.
/// Uses real services only:
/// - Anisette endpoint health check performs a real HTTPS GET and persists verified endpoints.
/// - Apple ID sign-in and 2FA call `accountService` / `twoFactorService` directly and NEVER fake success.
/// - Users can continue in Offline Mode to use the IPA Inspector, Sources, and diagnostics immediately.
public struct LoginView: View {
    @EnvironmentObject private var environment: AppEnvironment
    @EnvironmentObject private var coordinator: AppCoordinator

    @State private var email = ""
    @State private var password = ""
    @State private var twoFactorCode = ""
    @State private var anisetteURL = AnisetteService.defaultPresets.first?.baseURL.absoluteString ?? "https://ani.sidestore.io"
    @State private var showAnisetteSection = false
    @State private var autoFallbackEnabled = true
    @State private var anisetteStatus: AnisetteHealthStatus?
    @State private var isTestingAnisette = false

    @State private var authState: AuthenticationState = .signedOut
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var infoMessage: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                LocSignBackdrop()

                ScrollView {
                    VStack(spacing: 18) {
                        brandingHeader

                        if authState == .awaitingTwoFactor {
                            twoFactorCard
                        } else {
                            signInCard
                        }

                        anisetteConfigurationCard

                        if let infoMessage {
                            feedbackCard(icon: "checkmark.circle.fill", color: LocSignTheme.statusSuccess, text: infoMessage)
                        }
                        if let errorMessage {
                            feedbackCard(icon: "exclamationmark.triangle.fill", color: LocSignTheme.statusWarning, text: errorMessage)
                        }

                        offlineModeSection
                        privacyFootnote
                    }
                    .padding(LocSignTheme.standardSpacing)
                    .padding(.vertical, 10)
                }
            }
            .navigationBarHidden(true)
            .task {
                authState = await environment.accountService.currentAuthenticationState()
                if let first = await environment.anisetteService.configuredEndpoints().first {
                    anisetteURL = first.baseURL.absoluteString
                }
                if let concrete = environment.anisetteService as? AnisetteService {
                    autoFallbackEnabled = await concrete.isAutoFallbackEnabled()
                }
            }
        }
    }

    private var brandingHeader: some View {
        VStack(spacing: 12) {
            LocSignAnimatedHero(
                image: LocSignAssets.Heroes.accountAuth,
                size: 102,
                cornerRadius: 26,
                glowColor: LocSignTheme.accentSecondary
            )

            VStack(spacing: 4) {
                Text("LocSign")
                    .font(LocSignTypography.largeTitle)
                    .foregroundColor(LocSignTheme.textPrimary)
                Text("Sign locally. Install freely.")
                    .font(.subheadline)
                    .foregroundColor(LocSignTheme.accentSecondary)
            }

            StatusBadge(
                title: authState.displayTitle,
                color: statusColor
            )
        }
        .padding(.top, 8)
        .locSignEntrance(delay: 0.02)
    }

    private var signInCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Sign In with Apple Account")
                    .font(LocSignTypography.sectionHeader)
                    .foregroundColor(LocSignTheme.textPrimary)

                Text("Credentials are sent directly via the configured authentication provider and are never logged or stored in plaintext.")
                    .font(.caption)
                    .foregroundColor(LocSignTheme.textSecondary)

                TextField("Apple ID / Email", text: $email)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                    .padding(12)
                    .background(LocSignTheme.backgroundPrimary.opacity(0.75))
                    .cornerRadius(LocSignTheme.cornerRadiusSmall)

                SecureField("Password", text: $password)
                    .textContentType(.password)
                    .padding(12)
                    .background(LocSignTheme.backgroundPrimary.opacity(0.75))
                    .cornerRadius(LocSignTheme.cornerRadiusSmall)

                Button {
                    Task { await attemptSignIn() }
                } label: {
                    HStack(spacing: 8) {
                        if isSubmitting {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "arrow.right.circle.fill")
                        }
                        Text(isSubmitting ? "Authenticating..." : "Sign In")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(LocSignTheme.accent)
                .disabled(isSubmitting || !canSubmitCredentials)
            }
        }
    }

    private var twoFactorCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    LocSignPulseDot(isActive: true, activeColor: LocSignTheme.statusWarning, size: 8)
                    Text("Two-Factor Verification")
                        .font(LocSignTypography.sectionHeader)
                        .foregroundColor(LocSignTheme.textPrimary)
                }
                Text("Enter the 6-digit verification code sent to your trusted device.")
                    .font(.caption)
                    .foregroundColor(LocSignTheme.textSecondary)

                TextField("6-digit code", text: $twoFactorCode)
                    .textContentType(.oneTimeCode)
                    .keyboardType(.numberPad)
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(12)
                    .background(LocSignTheme.backgroundPrimary.opacity(0.75))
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
                    Button {
                        Task { await attemptTwoFactor() }
                    } label: {
                        HStack(spacing: 6) {
                            if isSubmitting { ProgressView().tint(.white) }
                            Text("Verify Code")
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocSignTheme.accent)
                    .disabled(isSubmitting || twoFactorCode.count < 6)

                    Button("Resend") {
                        Task {
                            errorMessage = nil
                            do {
                                try await environment.twoFactorService.requestResendCode()
                                infoMessage = "Verification code resent to your trusted device."
                            } catch {
                                errorMessage = error.localizedDescription
                            }
                        }
                    }
                    .buttonStyle(.bordered)
                    .tint(LocSignTheme.accentSecondary)
                    .disabled(isSubmitting)

                    Button("Cancel", role: .cancel) {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                            authState = .signedOut
                            twoFactorCode = ""
                            infoMessage = nil
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private var anisetteConfigurationCard: some View {
        GlassCard {
            DisclosureGroup(isExpanded: $showAnisetteSection) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Pick a preset HTTPS Anisette v3 server below or enter your own trusted endpoint.")
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary)

                    Menu {
                        ForEach(AnisetteService.defaultPresets) { preset in
                            Button {
                                anisetteURL = preset.baseURL.absoluteString
                            } label: {
                                Text("\(preset.name) — \(preset.baseURL.host ?? "")")
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "list.bullet.rectangle")
                            Text("Choose Preset Server")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.caption2)
                        }
                        .padding(10)
                        .background(LocSignTheme.backgroundPrimary.opacity(0.65))
                        .cornerRadius(LocSignTheme.cornerRadiusSmall)
                    }

                    TextField("https://ani.sidestore.io", text: $anisetteURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .padding(10)
                        .background(LocSignTheme.backgroundPrimary.opacity(0.75))
                        .cornerRadius(LocSignTheme.cornerRadiusSmall)

                    Toggle("Auto-fallback to presets if unreachable", isOn: $autoFallbackEnabled)
                        .font(.caption2)
                        .foregroundColor(LocSignTheme.textSecondary)
                        .tint(LocSignTheme.accentSecondary)
                        .onChange(of: autoFallbackEnabled) { newValue in
                            if let concrete = environment.anisetteService as? AnisetteService {
                                Task { await concrete.setAutoFallbackEnabled(newValue) }
                            }
                        }

                    Button {
                        Task { await testAndSaveAnisette() }
                    } label: {
                        HStack(spacing: 6) {
                            if isTestingAnisette { ProgressView() }
                            else { Image(systemName: "waveform.path.ecg") }
                            Text(isTestingAnisette ? "Testing HTTPS Endpoint..." : "Test & Save Endpoint")
                                .font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.bordered)
                    .tint(LocSignTheme.accentSecondary)
                    .disabled(isTestingAnisette || anisetteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if let status = anisetteStatus {
                        HStack(spacing: 6) {
                            Image(systemName: status.isReachable ? "checkmark.seal.fill" : "xmark.octagon.fill")
                                .foregroundColor(status.isReachable ? LocSignTheme.statusSuccess : LocSignTheme.statusError)
                            Text(status.message)
                                .font(.caption2)
                                .foregroundColor(LocSignTheme.textSecondary)
                        }
                    }
                }
                .padding(.top, 8)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "network.badge.shield.half.filled")
                        .foregroundColor(LocSignTheme.accentSecondary)
                    Text("Anisette Server (Required for Sign In)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(LocSignTheme.textPrimary)
                }
            }
            .tint(LocSignTheme.accentSecondary)
        }
    }

    private var offlineModeSection: some View {
        VStack(spacing: 8) {
            Button {
                coordinator.continueInOfflineMode()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "folder.badge.gearshape")
                    Text("Continue Offline")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundColor(LocSignTheme.accentSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(
                    RoundedRectangle(cornerRadius: LocSignTheme.cornerRadiusMedium, style: .continuous)
                        .fill(LocSignTheme.backgroundElevated.opacity(0.75))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: LocSignTheme.cornerRadiusMedium, style: .continuous)
                        .stroke(LocSignTheme.accentSecondary.opacity(0.35), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            Text("Inspect IPAs, browse Sources, import Pairing Files & check LocalVPN status without signing in.")
                .font(.caption2)
                .foregroundColor(LocSignTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
    }

    private var privacyFootnote: some View {
        Text("LocSign uses a local GSA SRP-6a client with your configured HTTPS Anisette v3 server. Passwords, OTPs, and tokens are never logged or stored in plaintext. Not affiliated with Apple Inc.")
            .font(.caption2)
            .foregroundColor(LocSignTheme.textSecondary.opacity(0.85))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 8)
    }

    private func feedbackCard(icon: String, color: Color, text: String) -> some View {
        GlassCard(padding: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: icon)
                    .foregroundColor(color)
                Text(text)
                    .font(.caption)
                    .foregroundColor(LocSignTheme.textPrimary)
                Spacer(minLength: 0)
            }
        }
    }

    private var canSubmitCredentials: Bool {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedEmail.contains("@") && !password.isEmpty
    }

    private var statusColor: Color {
        switch authState {
        case .signedIn: return LocSignTheme.statusSuccess
        case .awaitingTwoFactor, .authenticating: return LocSignTheme.statusWarning
        case .expired, .unavailable: return LocSignTheme.statusError
        case .signedOut: return LocSignTheme.statusNeutral
        }
    }

    private func attemptSignIn() async {
        errorMessage = nil
        infoMessage = nil
        isSubmitting = true
        let submittedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let submittedPassword = password
        password = "" // Clear from view state immediately

        defer { isSubmitting = false }

        do {
            let newState = try await environment.accountService.signIn(
                appleID: submittedEmail,
                password: submittedPassword
            )
            authState = newState
            if case .signedIn = newState {
                infoMessage = "Signed in successfully."
                coordinator.completeAuthenticatedOnboarding()
            } else if case .awaitingTwoFactor = newState {
                infoMessage = "Two-factor verification required."
            }
        } catch {
            authState = .unavailable(reason: error.localizedDescription)
            let raw = error.localizedDescription
            let hint: String
            if raw.contains("-20101") {
                hint = "Tip: Apple returned -20101. Double-check your password (no extra spaces) or tap \"Test & Save Endpoint\" above to refresh Anisette v3."
            } else if raw.contains("-22411") || raw.contains("-29004") {
                hint = "Tip: Anisette data may be stale or rejected. Check device clock & try another preset server above."
            } else if raw.contains("-20209") {
                hint = "Tip: Your Apple Account appears locked. Unlock it at appleid.apple.com."
            } else {
                hint = "Check 'Anisette Server' above or tap \"Continue Offline\" to use the IPA Inspector, Sources, and diagnostics right away."
            }
            errorMessage = "\(raw)\n\n\(hint)"
        }
    }

    private func attemptTwoFactor() async {
        errorMessage = nil
        infoMessage = nil
        isSubmitting = true
        let code = twoFactorCode.trimmingCharacters(in: .whitespaces)
        twoFactorCode = ""

        defer { isSubmitting = false }

        do {
            let newState = try await environment.twoFactorService.submitVerificationCode(code)
            authState = newState
            if case .signedIn = newState {
                coordinator.completeAuthenticatedOnboarding()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func testAndSaveAnisette() async {
        errorMessage = nil
        infoMessage = nil
        isTestingAnisette = true
        defer { isTestingAnisette = false }

        do {
            let validated = try AnisetteService.normalizeEndpointURL(anisetteURL)
            let hostName = validated.host ?? "Custom Anisette"
            let endpoint = AnisetteEndpoint(name: hostName, baseURL: validated)
            let health = await environment.anisetteService.checkHealth(of: endpoint)
            anisetteStatus = health
            if health.isReachable {
                try await environment.anisetteService.addEndpoint(endpoint)
                anisetteURL = validated.absoluteString
                infoMessage = "Verified & saved '\(hostName)' (\(health.latencyMilliseconds ?? 0) ms)."
                return
            }

            if autoFallbackEnabled, let concrete = environment.anisetteService as? AnisetteService {
                let resolution = try await concrete.fetchAnisetteDataWithFallback(preferred: endpoint)
                try await concrete.addEndpoint(resolution.endpoint)
                anisetteURL = resolution.endpoint.baseURL.absoluteString
                anisetteStatus = AnisetteHealthStatus(
                    endpoint: resolution.endpoint,
                    isReachable: true,
                    latencyMilliseconds: nil,
                    checkedAt: Date(),
                    message: "Using fallback preset '\(resolution.endpoint.name)'"
                )
                infoMessage = "'\(hostName)' was unavailable. Verified & saved fallback '\(resolution.endpoint.baseURL.host ?? resolution.endpoint.name)'."
                return
            }

            errorMessage = "Endpoint check failed: \(health.message)"
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
