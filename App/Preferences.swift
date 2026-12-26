import SwiftUI
import BernardCore

struct PreferencesView: View {
    @Environment(\.dismiss) var dismiss
    @Binding var settings: Settings
    @State private var form: Settings
    @State private var token = ""
    @State private var usage: Usage?
    @State private var checking = false
    @State private var error = ""

    init(settings: Binding<Settings>) {
        self._settings = settings
        self._form = State(initialValue: settings.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink { GuideView(embedded: true) } label: {
                        Label("Writing, screen & voice setup", systemImage: "book")
                    }
                }
                Section {
                    Toggle("Offline demo", isOn: $form.demo)
                    TextField("https://your-server", text: $form.server)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        .accessibilityLabel("Server URL")
                    SecureField(Pairing.token(for: form.server) == nil ? "Bernard pairing token" : "Paired · Enter to replace token", text: $token)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button { check() } label: {
                        if checking { ProgressView() } else { Text("Test connection & check usage") }
                    }.disabled(checking)
                    if let usage {
                        LabeledContent(usage.mock ? "Mock server" : "Live server", value: "\(usage.requests) requests")
                        LabeledContent("Estimated spend today",
                            value: String(format: "$%.3f of $%.2f", usage.estimatedUSD, usage.limitUSD))
                        Text("UTC day. Voice uses a reserve per session. Actual costs may be higher.").font(.caption).foregroundStyle(.secondary)
                    }
                    if !error.isEmpty { Text(error).foregroundStyle(.red).font(.footnote) }
                } header: { Text("Connection") } footer: {
                    Text("Paste your Mac’s Wi-Fi pairing code in the token field to fill in its address, or enter a server URL and token. Test the connection, turn off demo and save. Keep your OpenAI key on the Mac.")
                }
                Section("Assistant") {
                    picker("Language", $form.language, ["English", "Spanish"])
                    picker("Length", $form.length, ["Brief", "Balanced", "Detailed"])
                    TextField("Personal instructions", text: $form.instructions, axis: .vertical).lineLimit(2...5)
                    TextField("My Style · How should I write?", text: $form.style, axis: .vertical).lineLimit(2...5)
                }
                Section("Models & voice") {
                    picker("Text", $form.textModel, ["gpt-5.4-mini", "gpt-5.4", "gpt-6.3-astra"])
                    picker("Vision", $form.visionModel, ["gpt-5.4-mini", "gpt-5.4", "gpt-6.3-astra"])
                    picker("Realtime", $form.realtimeModel, ["gpt-realtime-2.1", "gpt-realtime-2", "gpt-realtime"])
                    picker("Voice", $form.voice, ["marin", "cedar", "alloy", "ash", "ballad", "coral", "echo", "sage", "shimmer", "verse"])
                    Toggle("Text-only voice replies", isOn: $form.textOnly)
                }
                Section {
                    Toggle("Save recent answers", isOn: $form.historyEnabled)
                    Button("Forget server token", role: .destructive) {
                        Pairing.forget()
                        token = ""
                        usage = nil
                        form.demo = true
                        settings.demo = true
                        try? settings.save()
                    }
                } header: { Text("Privacy") } footer: {
                    Text("Keep the last 30 text requests and answers from this app on this iPhone. Turning this off clears them. Images, voice, extension and Shortcut requests are excluded. Fact-check uses web search.")
                }
            }
            .onChange(of: form.server) { usage = nil }
            .onChange(of: token) {
                usage = nil
                if let local = LocalPairing(token) { form.server = local.server }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(checking) }
            }
        }
    }
    func picker(_ title: String, _ value: Binding<String>, _ choices: [String]) -> some View {
        Picker(title, selection: value) { ForEach(choices, id: \.self) { Text($0).tag($0) } }
    }
    func check() {
        checking = true
        usage = nil
        error = ""
        let server = form.server, entry = token
        let client = APIClient(settings: form, pairingToken: token.isEmpty ? nil : token)
        Task {
            defer { checking = false }
            do {
                let data = try await client.usage()
                if form.server == server && token == entry { usage = data }
            } catch { self.error = error.localizedDescription }
        }
    }
    func save() {
        do {
            form.server = form.server.trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty || !form.demo {
                _ = try form.endpoint()
                if !token.isEmpty { try Pairing.save(token, for: form.server) }
                guard Pairing.token(for: form.server) != nil else { throw ClientError.unpaired }
            }
            try form.save()
            settings = form
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

struct GuideView: View {
    @Environment(\.dismiss) var dismiss
    var embedded = false
    var body: some View {
        if embedded { guide } else {
            NavigationStack { guide.toolbar { Button("Done") { dismiss() } } }
        }
    }
    var guide: some View {
        List {
            Section("Live assistance") {
                Text("Tap Live to type with the microphone off, or Talk to start by voice. Switch with the microphone button. Try “Draft a text saying I’m ten minutes late” or “Find a bakery in Maps.”")
                Text("Review actions before continuing. With an approved screen share, you can include a frame with every question. Stop sharing before opening private content.")
                if RunnerMode.enabled {
                    Text("Xcode controls are active for up to five minutes. Try “Open Calendar” or “Find Bluetooth in Settings.”")
                }
            }
            Section("Edit a selection") {
                Text("In Bernard, select text in the input field and choose Bernard → Proofread or Rewrite. Review the result before tapping Replace.")
                Text("In another app, select text → Share → Bernard. Pick an edit and tap Copy & Close. Select the original and paste. Pin Bernard under Edit Actions in the Share sheet.")
            }
            Section("Action Button") {
                Text("In Shortcuts, make a shortcut named Ask Screen. Add Take Screenshot, then Dictate Text, then Ask Bernard About Screen.")
                Text("Set Screenshot to the first action’s output, Action to Ask anything, and Question to Dictated Text. Add Show Result with Bernard’s answer.")
                Text("Choose Settings → Action Button → Shortcut → Ask Screen. Run it once unlocked to allow access.")
            }
            Section("Hey Bernard") {
                Text("Create a shortcut with Talk to Bernard. Under Settings → Accessibility → Vocal Shortcuts, choose that shortcut and train the phrase Hey Bernard.")
                Text("During a voice session your microphone streams to OpenAI. For questions about other apps, start Share screen and approve the iOS 27 picker. End voice and sharing separately.")
            }
        }.navigationTitle("Quick setup")
    }
}
