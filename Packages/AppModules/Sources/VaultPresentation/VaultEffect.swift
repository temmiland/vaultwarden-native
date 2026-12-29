import Domain

public enum VaultEffect {
    case loadVault
    case reviewPasskeyRegistrationRecovery
    case abandonPasskeyRegistrationRecovery(PasskeyRegistrationRecoveryReview)
    case saveDraft
    /// Carries its target. Dismissing the alert clears the pending ID before this effect runs.
    case confirmDelete(CipherID)
    case regeneratePassword
    case refreshTotp(VaultItemContext)
    case loadPasskeys(VaultItemContext)

    case pickAttachment(cipherID: CipherID)
    case downloadAttachment(VaultAttachmentReference)
    case confirmDeleteAttachment(VaultAttachmentReference)
}
