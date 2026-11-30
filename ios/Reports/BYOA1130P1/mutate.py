# Applies one mutation per behaviour; each new test should fail under it.
import sys
R='/Users/u_mo_c/Documents/taption studio/.claude/worktrees/byoa-phase1-257db0/'
M=[
 ('ios/Taption/Core/Release/AI/AIProviderCapabilityRegistry.swift',
  'availability: .notAdmitted,\n            connection: .userKeyEnabled','availability: .notAdmitted,\n            connection: .listedDisabled'),
 ('ios/Taption/Core/Release/AI/AIProviderCapabilityRegistry.swift',
  '        case .downloadedLocalLLM:\n            return .localLLM','        case .downloadedLocalLLM:\n            return nil'),
 ('ios/Taption/Core/Release/AI/AIProviderCapabilityRegistry.swift',
  '            id: .claude,\n            capabilities: [],','            id: .claude,\n            capabilities: [.proofreading],'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport.swift',
  'request.setValue(key, forHTTPHeaderField: "x-api-key")','request.setValue("", forHTTPHeaderField: "x-api-key")'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport.swift',
  '            guard let stored = try credentials.readKey(for: provider) else {\n                return .failed(.missingCredential)\n            }\n            key = stored','            key = try credentials.readKey(for: provider) ?? ""'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport.swift',
  '            return .failed(.credentialUnreadable)','            return .failed(.missingCredential)'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport.swift',
  '        case "authentication_error": return .invalidCredential','        case "authentication_error": return .unexpectedResponse'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport.swift',
  '        case 401: return .invalidCredential','        case 401: return .unexpectedResponse'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport.swift',
  '                  model.id == expectedModelID else {','                  !model.id.isEmpty else {'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAITransport.swift',
  '        case .timedOut:\n            return .timedOut','        case .timedOut:\n            return .offline'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAICredentialStore.swift',
  '        guard !trimmed.isEmpty, trimmed.count <= maximumLength else { return nil }','        guard !trimmed.isEmpty else { return nil }'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAICredentialStore.swift',
  '        case errSecSuccess:\n            return\n        case errSecItemNotFound:','        case errSecSuccess:\n            return\n        case errSecItemNotFound where false:'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAICredentialStore.swift',
  '        guard let normalized = ExternalAICredentialKey.normalized(key) else {\n            throw ExternalAICredentialError.invalidKey\n        }','        let normalized = key'),
 ('ios/Taption/Core/Release/ExternalAI/ExternalAIConsentStore.swift',
  '        return grantedProjectIDs().contains(projectID.uuidString)','        return !grantedProjectIDs().isEmpty'),
 ('ios/Taption/UI/Release/Features/ExternalAI/ExternalAIConnectionCoordinator.swift',
  '        keyDraft = ""\n        keyMessage = nil\n        hasStoredKey = true','        keyMessage = nil\n        hasStoredKey = true'),
 ('ios/Taption/UI/Release/Features/ExternalAI/ExternalAIConnectionCoordinator.swift',
  '            keyMessage = .saveFailed\n            return','            hasStoredKey = true\n            return'),
 ('ios/Taption/UI/Release/Features/ExternalAI/ExternalAIConnectionCoordinator.swift',
  '        hasStoredKey = false\n        resetCheck()','        hasStoredKey = false'),
 ('ios/Taption/UI/Release/Features/ExternalAI/ExternalAIConnectionCoordinator.swift',
  '        guard generation == checkGeneration else { return }','        _ = generation'),
 ('ios/Taption/UI/Release/Features/ExternalAI/ExternalAIConnectionCoordinator.swift',
  '        isProjectConsentGranted = projectID.map { consent.isConsentGranted(projectID: $0) } ?? false\n    }\n\n    private','        _ = consent\n    }\n\n    private'),
 ('ios/Taption/UI/Release/Features/ExternalAI/ExternalAIConnectionCoordinator.swift',
  '            ExternalAIConnectionProviderRow(id: $0.id, isEnabled: $0.connection == .userKeyEnabled)','            ExternalAIConnectionProviderRow(id: $0.id, isEnabled: true)'),
 ('ios/Taption/UI/Release/Features/ExternalAI/ExternalAIConnectionStrings.swift',
  'static let settingsAIConnectionNoProjectMessage = "Open a saved project to choose."','static let settingsAIConnectionNoProjectMessage = "Open a saved project to choose it."'),
]
for path,old,new in M:
    p=R+path; s=open(p).read()
    assert s.count(old)>=1,(path,old[:60])
    s=s.replace(old,new,1); open(p,'w').write(s)
print('applied',len(M))
