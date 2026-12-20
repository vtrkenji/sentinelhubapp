class Camera {
  final int id;
  final String name;
  final String rtspUrl;
  final String? rtspUrlSecondary;
  final String? description;
  final bool isActive;
  final String? snapshotFormat;
  final String? bitrate;
  final String? groupName;
  final List<String> extraRtspUrls;

  Camera({
    required this.id,
    required this.name,
    required this.rtspUrl,
    this.rtspUrlSecondary,
    this.description,
    this.isActive = true,
    this.snapshotFormat,
    this.bitrate,
    this.groupName,
    this.extraRtspUrls = const [],
  });

  factory Camera.fromJson(Map<String, dynamic> json) {
    return Camera(
      id: json['id'] as int,
      name: json['name'] as String,
      rtspUrl: json['rtspUrl'] as String,
      rtspUrlSecondary: json['rtspUrlSecondary'] as String?,
      description: json['description'] as String?,
      isActive: json['isActive'] as bool? ?? true,
      snapshotFormat: json['snapshotFormat'] as String?,
      bitrate: json['bitrate'] as String?,
      groupName: json['groupName'] as String?,
      extraRtspUrls: (json['extraRtspUrls'] as List<dynamic>? ?? const [])
          .map((url) => url.toString())
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'rtspUrl': rtspUrl,
      'rtspUrlSecondary': rtspUrlSecondary,
      'description': description,
      'isActive': isActive,
      'snapshotFormat': snapshotFormat,
      'bitrate': bitrate,
      'groupName': groupName,
      'extraRtspUrls': extraRtspUrls,
    };
  }

  Camera copyWith({
    int? id,
    String? name,
    String? rtspUrl,
    String? rtspUrlSecondary,
    String? description,
    bool? isActive,
    String? snapshotFormat,
    String? bitrate,
    String? groupName,
    bool clearGroupName = false,
    List<String>? extraRtspUrls,
    bool clearSecondary = false,
  }) {
    return Camera(
      id: id ?? this.id,
      name: name ?? this.name,
      rtspUrl: rtspUrl ?? this.rtspUrl,
      rtspUrlSecondary:
          clearSecondary ? null : (rtspUrlSecondary ?? this.rtspUrlSecondary),
      description: description ?? this.description,
      isActive: isActive ?? this.isActive,
      snapshotFormat: snapshotFormat ?? this.snapshotFormat,
      bitrate: bitrate ?? this.bitrate,
      groupName: clearGroupName ? null : (groupName ?? this.groupName),
      extraRtspUrls: extraRtspUrls ?? this.extraRtspUrls,
    );
  }

  String? get normalizedGroupName {
    final value = groupName?.trim();
    if (value == null || value.isEmpty) return null;
    return value;
  }

  List<String> get liveRtspUrls {
    final urls = <String>[];
    void add(String? raw) {
      final url = raw?.trim() ?? '';
      if (!isValidRtspUrl(url) || urls.contains(url)) return;
      urls.add(url);
    }

    add(rtspUrl);
    for (final url in extraRtspUrls) {
      add(url);
    }
    return urls;
  }

  List<Camera> get liveViews {
    final urls = liveRtspUrls;
    if (urls.length <= 1) return [this];
    return [
      for (var index = 0; index < urls.length; index++)
        copyWith(
          id: id * 1000 + index,
          name: index == 0 ? name : '$name ${index + 1}',
          rtspUrl: urls[index],
          extraRtspUrls: const [],
          clearSecondary: true,
          clearGroupName: true,
        ),
    ];
  }

  String get activeRtspUrl {
    final secondary = rtspUrlSecondary?.trim();
    if (secondary?.isNotEmpty == true && isValidRtspUrl(secondary!)) {
      return secondary;
    }
    return rtspUrl.trim();
  }

  bool get hasValidRtspUrl => isValidRtspUrl(activeRtspUrl);

  static bool isValidRtspUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    return uri != null &&
        uri.scheme.toLowerCase() == 'rtsp' &&
        uri.host.isNotEmpty;
  }
}
