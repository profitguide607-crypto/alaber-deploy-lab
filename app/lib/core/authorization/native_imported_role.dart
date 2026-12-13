/// Shape check for presentation and remove-only requests, never a permission
/// grant or proof of ownership. The server verifies the immutable import tuple.
bool isNativeImportedRole(String code) =>
    RegExp(r'^native:v[12]:[a-f0-9]{64}$').hasMatch(code);
