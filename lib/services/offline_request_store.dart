export 'offline_request_store_native.dart'
    if (dart.library.js_interop) 'offline_request_store_web.dart';

typedef PendingRequest = ({String id, String endpoint, String jsonData});
