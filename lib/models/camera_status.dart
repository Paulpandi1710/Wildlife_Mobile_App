class CameraStatus {
  const CameraStatus({
    required this.cameraId,
    required this.isLive,
    required this.secondsSinceLastFrame,
  });

  final String cameraId;
  final bool isLive;
  final double secondsSinceLastFrame;

  factory CameraStatus.fromJson(Map<String, dynamic> json) {
    return CameraStatus(
      cameraId: (json['camera_id'] ?? '').toString(),
      isLive: json['is_live'] == true,
      secondsSinceLastFrame: switch (json['seconds_since_last_frame']) {
        num value => value.toDouble(),
        String value => double.tryParse(value) ?? 0,
        _ => 0,
      },
    );
  }
}
