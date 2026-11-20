import Foundation

public enum SupabaseConfig {
    private static let secretsDict: [String: Any]? = {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let data = try? Data(contentsOf: url),
              let dict = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return nil
        }
        return dict
    }()
    
    public static var projectURL: String {
        if let env = ProcessInfo.processInfo.environment["SUPABASE_URL"], !env.isEmpty {
            return env
        }
        return (secretsDict?["SUPABASE_URL"] as? String) ?? ""
    }
    
    public static var anonKey: String {
        if let env = ProcessInfo.processInfo.environment["SUPABASE_ANON_KEY"], !env.isEmpty {
            return env
        }
        return (secretsDict?["SUPABASE_ANON_KEY"] as? String) ?? ""
    }
    
    public static var isConfigured: Bool {
        !projectURL.isEmpty &&
        !anonKey.isEmpty &&
        !projectURL.contains("TU-PROYECTO") &&
        !anonKey.contains("TU_SUPABASE") &&
        URL(string: projectURL) != nil
    }
}
