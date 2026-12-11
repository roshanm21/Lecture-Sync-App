class Settings {
  String? defaultModelId;
  String offlineModelId = '';
  String onlineModelEndpoint = '';
  int threads = 2;
  double hotwordScore = 2.0;
  int ruleThreshold = 2;
  int port = 8765;
  String userName = '';

  Map<String, dynamic> toJson() => {
        'defaultModelId': defaultModelId,
        'offlineModelId': offlineModelId,
        'onlineModelEndpoint': onlineModelEndpoint,
        'threads': threads,
        'hotwordScore': hotwordScore,
        'ruleThreshold': ruleThreshold,
        'port': port,
        'userName': userName,
      };

  void load(Map<String, dynamic> j) {
    defaultModelId = j['defaultModelId'] as String?;
    offlineModelId = (j['offlineModelId'] as String?) ?? offlineModelId;
    onlineModelEndpoint =
        (j['onlineModelEndpoint'] as String?) ?? onlineModelEndpoint;
    threads = (j['threads'] as num?)?.toInt() ?? threads;
    hotwordScore = (j['hotwordScore'] as num?)?.toDouble() ?? hotwordScore;
    ruleThreshold = (j['ruleThreshold'] as num?)?.toInt() ?? ruleThreshold;
    port = (j['port'] as num?)?.toInt() ?? port;
    userName = (j['userName'] as String?) ?? userName;
  }
}
