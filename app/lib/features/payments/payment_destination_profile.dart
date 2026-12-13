/// Public payment display configuration only; never a collection instruction.
/// Reference remains required even when administrators change its label.
class PaymentDestinationProfile {
  const PaymentDestinationProfile({
    this.displayName = '',
    this.publicAccount = '',
    this.accountHolder = '',
    this.instructions = '',
    this.iconUrl = '',
    this.appUrl = '',
    this.storeUrl = '',
    this.showProvider = true,
    this.showAccount = false,
    this.showInstructions = true,
    this.referenceLabel = 'مرجع التحويل',
    this.revision = 0,
    this.requireSenderAccount = false,
    this.requireAttachment = false,
    this.qrImage = '',
  });
  final String displayName, publicAccount, accountHolder, instructions;
  final String iconUrl, appUrl, storeUrl, referenceLabel;
  final bool showProvider, showAccount, showInstructions;
  final int revision;
  final bool requireSenderAccount, requireAttachment;
  final String qrImage;
  factory PaymentDestinationProfile.fromJson(Map<String, dynamic> row) =>
      PaymentDestinationProfile(
        requireSenderAccount: row['requireSenderAccount'] == true,
        requireAttachment: row['requireAttachment'] == true,
        qrImage: '${row['qrImage'] ?? ''}',
        displayName: '${row['displayName'] ?? ''}',
        publicAccount: '${row['publicAccount'] ?? ''}',
        accountHolder: '${row['accountHolder'] ?? ''}',
        instructions: '${row['instructions'] ?? ''}',
        iconUrl: '${row['iconUrl'] ?? ''}',
        appUrl: '${row['appUrl'] ?? ''}',
        storeUrl: '${row['storeUrl'] ?? ''}',
        referenceLabel: '${row['referenceLabel'] ?? 'مرجع التحويل'}',
        showProvider: row['showProvider'] != false,
        showAccount: row['showAccount'] == true,
        showInstructions: row['showInstructions'] != false,
        revision: row['revision'] is int ? row['revision'] as int : 0,
      );
  Map<String, dynamic> toJson() => {
    'displayName': displayName,
    'publicAccount': publicAccount,
    'accountHolder': accountHolder,
    'instructions': instructions,
    'iconUrl': iconUrl,
    'appUrl': appUrl,
    'storeUrl': storeUrl,
    'showProvider': showProvider,
    'showAccount': showAccount,
    'showInstructions': showInstructions,
    'referenceLabel': referenceLabel,
    'revision': revision,
    if (requireSenderAccount) 'requireSenderAccount': true,
    if (requireAttachment) 'requireAttachment': true,
    if (qrImage.isNotEmpty) 'qrImage': qrImage,
  };
  Map<String, dynamic> publicFields({required String legacyInstructions}) => {
    'destination_name': showProvider ? displayName : '',
    'public_account': showAccount ? publicAccount : '',
    'account_holder': showAccount ? accountHolder : '',
    'public_instructions': showInstructions
        ? (instructions.isEmpty ? legacyInstructions : instructions)
        : '',
    'icon_url': iconUrl,
    'app_url': appUrl,
    'store_url': storeUrl,
    'reference_label': referenceLabel,
    'require_sender_account': requireSenderAccount,
    'require_attachment': requireAttachment,
    'qr_image': showAccount ? qrImage : '',
  };
}
