import CryptoKit
import Foundation

let args = CommandLine.arguments
let archive = try Data(contentsOf: URL(fileURLWithPath: args[1]), options: .mappedIfSafe)
guard let signature = Data(base64Encoded: args[2]),
      let rawKey = Data(base64Encoded: args[3]),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: rawKey),
      key.isValidSignature(signature, for: archive) else {
    fatalError("Archive does not match Dial's public update key")
}
