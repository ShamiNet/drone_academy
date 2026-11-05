import * as admin from "firebase-admin";
/**
 * Checks academy-scoped device bans without consulting shared app collections.
 * @param {Object} profile Protected academy profile.
 * @return {Promise<boolean>} Whether the bound device is banned.
 */
export async function academyDeviceBlocked(
  profile: Record<string, unknown>
): Promise<boolean> {
  const id = profile.lastDeviceId;
  if (
    typeof id !== "string" ||
    !/^academy_(android|ios)_[a-f0-9]{64}$/.test(id)
  ) {
    return false;
  }
  return (await admin.firestore().collection("blocked_devices").doc(id).get())
    .exists;
}
