class UpdateDelivery {
  static String memberUrl(Map<String, dynamic> config) {
    final raw = config['usePublishedApkForUpdate'] == true
        ? config['latestApkUrl']
        : (config['manualUpdateUrl'] ?? config['updateUrl']);
    final uri = Uri.tryParse(raw?.toString() ?? '');
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
        ? uri.toString()
        : '';
  }
}
