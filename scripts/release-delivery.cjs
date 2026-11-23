// Keep the owner share link independent from the member update destination.
function deliveryPolicy(fields, publishedUrl) {
  const enabled = fields.usePublishedApkForUpdate?.booleanValue === true;
  const manualUrl = fields.manualUpdateUrl?.stringValue ??
    (fields.usePublishedApkForUpdate?.booleanValue === false &&
      fields.updateUrl?.stringValue !== fields.latestApkUrl?.stringValue
      ? (fields.updateUrl?.stringValue ?? '') : '');
  return {enabled, manualUrl, memberUrl: enabled ? publishedUrl : manualUrl};
}
module.exports = {deliveryPolicy};
