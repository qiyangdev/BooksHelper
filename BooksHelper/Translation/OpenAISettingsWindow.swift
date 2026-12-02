import AppKit

final class OpenAISettingsWindow: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSToolbarItemValidation,
    NSTextFieldDelegate
{
    private static let save = NSToolbarItem.Identifier("SaveOpenAIKey")
    private static let remove = NSToolbarItem.Identifier("RemoveOpenAIKey")

    private let keychain: OpenAIKeychain
    private let onKeyChange: () -> Void
    private let keyField = NSSecureTextField()
    private let status = NSTextField(wrappingLabelWithString: "")
    private var hasKey = false
    private var isBusy = false

    init(keychain: OpenAIKeychain, onKeyChange: @escaping () -> Void) {
        self.keychain = keychain
        self.onKeyChange = onKeyChange
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 150),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        super.init(window: window)
        window.title = String(localized: "OpenAI Settings")
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentView = makeContentView()
        window.initialFirstResponder = keyField

        let toolbar = NSToolbar(identifier: "OpenAISettingsToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.center()
        showKeyStatus()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func present() {
        NSApp.activate()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        guard !isBusy else { return }
        updateKeychain { try await $0.containsKey() }
    }

    func windowWillClose(_ notification: Notification) {
        window?.makeFirstResponder(nil)
        keyField.stringValue = ""
    }

    func controlTextDidChange(_ notification: Notification) {
        window?.toolbar?.validateVisibleItems()
    }

    private func makeContentView() -> NSView {
        let title = String(localized: "OpenAI API Key")
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        keyField.setAccessibilityLabel(title)
        keyField.bezelStyle = .roundedBezel
        keyField.placeholderString = String(localized: "Paste API key")
        keyField.target = self
        keyField.action = #selector(saveKey)
        keyField.delegate = self
        status.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        let form = NSStackView(views: [label, keyField, status])
        form.orientation = .vertical
        form.alignment = .leading
        form.spacing = 8
        form.translatesAutoresizingMaskIntoConstraints = false
        let view = NSView()
        view.addSubview(form)
        NSLayoutConstraint.activate([
            form.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            form.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            form.topAnchor.constraint(equalTo: view.topAnchor, constant: 24),
            keyField.widthAnchor.constraint(equalTo: form.widthAnchor),
            status.widthAnchor.constraint(equalTo: form.widthAnchor),
        ])
        return view
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.remove, Self.save]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.target = self
        item.isBordered = true
        switch itemIdentifier {
        case Self.save:
            item.label = String(localized: "Save Key")
            item.image = NSImage(systemSymbolName: "checkmark", accessibilityDescription: item.label)
            item.action = #selector(saveKey)
        case Self.remove:
            item.label = String(localized: "Remove Key")
            item.image = NSImage(systemSymbolName: "trash", accessibilityDescription: item.label)
            item.action = #selector(confirmRemoval)
        default:
            return nil
        }
        item.toolTip = item.label
        return item
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool {
        guard !isBusy else { return false }
        return item.itemIdentifier == Self.save ? !enteredKey.isEmpty : hasKey
    }

    private var enteredKey: String {
        keyField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @objc private func saveKey() {
        let key = enteredKey
        guard !isBusy, !key.isEmpty else { return }
        window?.makeFirstResponder(nil)
        updateKeychain(changingKey: true) {
            try await $0.save(key)
            return true
        }
    }

    @objc private func confirmRemoval() {
        guard !isBusy, hasKey, let window else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Remove the saved OpenAI API key?")
        alert.addButton(withTitle: String(localized: "Remove Key")).hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel")).keyEquivalent = "\u{1b}"
        alert.beginSheetModal(for: window) { [weak self] result in
            guard result == .alertFirstButtonReturn else { return }
            self?.updateKeychain(changingKey: true) {
                try await $0.remove()
                return false
            }
        }
    }

    private func updateKeychain(
        changingKey: Bool = false, _ operation: @escaping (OpenAIKeychain) async throws -> Bool
    ) {
        isBusy = true
        keyField.isEnabled = false
        window?.toolbar?.validateVisibleItems()
        Task {
            defer {
                isBusy = false
                keyField.isEnabled = true
                window?.toolbar?.validateVisibleItems()
            }
            do {
                hasKey = try await operation(keychain)
                if changingKey {
                    keyField.stringValue = ""
                    onKeyChange()
                }
                showKeyStatus()
            } catch {
                status.stringValue = String(localized: "Couldn’t access the Keychain. \(error.localizedDescription)")
                status.textColor = .systemRed
            }
        }
    }

    private func showKeyStatus() {
        status.stringValue = hasKey
            ? String(localized: "API key saved in your Keychain.")
            : String(localized: "Your API key will be saved in your Keychain.")
        status.textColor = .secondaryLabelColor
    }
}
