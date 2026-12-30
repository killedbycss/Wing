import Foundation
import CryptoKit
import Security
import LocalAuthentication

enum Vault {
    static func key(create:Bool,interactive:Bool=false) throws -> SymmetricKey {
        let id:[String:Any]=[kSecClass as String:kSecClassGenericPassword,
            kSecAttrService as String:"design.aircraft.Wing.storage",
            kSecAttrAccount as String:"local-v1"]
        var query=id
        query[kSecReturnData as String]=true
        let context=LAContext()
        context.interactionNotAllowed = !interactive
        query[kSecUseAuthenticationContext as String]=context
        var raw:CFTypeRef?
        let status=SecItemCopyMatching(query as CFDictionary,&raw)
        if status==errSecSuccess,let data=raw as? Data,data.count==32 {return SymmetricKey(data:data)}
        guard create,status==errSecItemNotFound else{throw CocoaError(.fileReadNoPermission)}
        let key=SymmetricKey(size:.bits256)
        var entry=id
        entry[kSecUseAuthenticationContext as String]=context
        entry[kSecValueData as String]=key.withUnsafeBytes{Data($0)}
        guard SecItemAdd(entry as CFDictionary,nil)==errSecSuccess else{throw CocoaError(.fileWriteNoPermission)}
        return key
    }
    static func seal(_ data:Data,_ key:SymmetricKey,_ purpose:String)throws->Data {
        let box=try AES.GCM.seal(data,using:key,authenticating:Data(purpose.utf8))
        guard let bytes=box.combined else{throw CocoaError(.fileWriteUnknown)}
        return bytes
    }
    static func open(_ data:Data,_ key:SymmetricKey,_ purpose:String)throws->Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined:data),using:key,authenticating:Data(purpose.utf8))
    }
}
