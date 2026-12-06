import 'dart:convert';

int nowMs() => DateTime.now().millisecondsSinceEpoch;

const kCategories = [
  'Games', 'Social', 'Shopping', 'Finance', 'Work', 'Utilities', 'Entertainment', 'Other'
];

class AppEntry {
  final String id;
  String name;
  String? imagePath;
  String category;
  String? developer, packageName, website, notes;
  bool isFavorite;
  int createdAt, updatedAt;

  AppEntry({
    required this.id,
    required this.name,
    this.imagePath,
    this.category = 'Other',
    this.developer,
    this.packageName,
    this.website,
    this.notes,
    this.isFavorite = false,
    int? createdAt,
    int? updatedAt,
  })  : createdAt = createdAt ?? nowMs(),
        updatedAt = updatedAt ?? nowMs();

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'image_path': imagePath,
        'category': category,
        'developer': developer,
        'package_name': packageName,
        'website': website,
        'notes': notes,
        'is_favorite': isFavorite ? 1 : 0,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory AppEntry.fromMap(Map<String, Object?> m) => AppEntry(
        id: m['id'] as String,
        name: m['name'] as String,
        imagePath: m['image_path'] as String?,
        category: (m['category'] as String?) ?? 'Other',
        developer: m['developer'] as String?,
        packageName: m['package_name'] as String?,
        website: m['website'] as String?,
        notes: m['notes'] as String?,
        isFavorite: (m['is_favorite'] as int? ?? 0) == 1,
        createdAt: m['created_at'] as int,
        updatedAt: m['updated_at'] as int,
      );

  /// Image files are device-local, so they are not part of backups/sync.
  Map<String, Object?> toPortable() => {...toMap(), 'image_path': null};
}

class Credential {
  final String id;
  String? appEntryId;
  String label;
  String username, email, password, phone, website, recovery, notes;
  List<String> tags;
  bool isFavorite;
  int createdAt, updatedAt;

  Credential({
    required this.id,
    this.appEntryId,
    required this.label,
    this.username = '',
    this.email = '',
    this.password = '',
    this.phone = '',
    this.website = '',
    this.recovery = '',
    this.notes = '',
    List<String>? tags,
    this.isFavorite = false,
    int? createdAt,
    int? updatedAt,
  })  : tags = tags ?? [],
        createdAt = createdAt ?? nowMs(),
        updatedAt = updatedAt ?? nowMs();

  /// The whole record is encrypted as one blob; only id/ids/timestamps sit in plaintext columns.
  Map<String, Object?> toJson() => {
        'id': id,
        'appEntryId': appEntryId,
        'label': label,
        'username': username,
        'email': email,
        'password': password,
        'phone': phone,
        'website': website,
        'recovery': recovery,
        'notes': notes,
        'tags': tags,
        'isFavorite': isFavorite,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
      };

  factory Credential.fromJson(Map<String, dynamic> j) => Credential(
        id: j['id'] as String,
        appEntryId: j['appEntryId'] as String?,
        label: j['label'] as String? ?? '',
        username: j['username'] as String? ?? '',
        email: j['email'] as String? ?? '',
        password: j['password'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        website: j['website'] as String? ?? '',
        recovery: j['recovery'] as String? ?? '',
        notes: j['notes'] as String? ?? '',
        tags: (j['tags'] as List?)?.cast<String>() ?? [],
        isFavorite: j['isFavorite'] as bool? ?? false,
        createdAt: j['createdAt'] as int,
        updatedAt: j['updatedAt'] as int,
      );

  String get identity => email.isNotEmpty ? email : (username.isNotEmpty ? username : '—');
  String encode() => jsonEncode(toJson());
}

class VaultFile {
  final String id;
  String? appEntryId;
  String displayName;
  String storedPath;
  String mimeType;
  int size;
  String extension;
  String description;
  bool isFavorite;
  int createdAt, updatedAt;

  VaultFile({
    required this.id,
    this.appEntryId,
    required this.displayName,
    required this.storedPath,
    this.mimeType = 'application/octet-stream',
    this.size = 0,
    this.extension = '',
    this.description = '',
    this.isFavorite = false,
    int? createdAt,
    int? updatedAt,
  })  : createdAt = createdAt ?? nowMs(),
        updatedAt = updatedAt ?? nowMs();

  Map<String, Object?> toMap() => {
        'id': id,
        'app_entry_id': appEntryId,
        'display_name': displayName,
        'stored_path': storedPath,
        'mime_type': mimeType,
        'size': size,
        'extension': extension,
        'description': description,
        'is_favorite': isFavorite ? 1 : 0,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory VaultFile.fromMap(Map<String, Object?> m) => VaultFile(
        id: m['id'] as String,
        appEntryId: m['app_entry_id'] as String?,
        displayName: m['display_name'] as String,
        storedPath: m['stored_path'] as String,
        mimeType: m['mime_type'] as String? ?? 'application/octet-stream',
        size: m['size'] as int? ?? 0,
        extension: m['extension'] as String? ?? '',
        description: m['description'] as String? ?? '',
        isFavorite: (m['is_favorite'] as int? ?? 0) == 1,
        createdAt: m['created_at'] as int,
        updatedAt: m['updated_at'] as int,
      );

  String get kind {
    final e = extension.toLowerCase();
    if (['apk', 'xapk', 'apks', 'apkm'].contains(e)) return 'APK';
    if (['jpg', 'jpeg', 'png', 'webp', 'gif', 'heic'].contains(e)) return 'Images';
    if (['mp4', 'mkv', 'mov', 'webm', 'avi'].contains(e)) return 'Video';
    if (['zip', 'rar', '7z', 'tar', 'gz'].contains(e)) return 'Archives';
    if (['pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'md', 'csv'].contains(e)) return 'Docs';
    return 'Other';
  }

  bool get isApk => kind == 'APK';
  Map<String, Object?> toPortable() => toMap(); // metadata only; file contents are never exported
}

const kFileKinds = ['APK', 'Docs', 'Images', 'Video', 'Archives', 'Other'];
