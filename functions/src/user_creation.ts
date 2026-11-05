import {createHash} from "node:crypto";
import {HttpsError} from "firebase-functions/v2/https";

export const OWNER_EMAIL = "kloklop8@gmail.com";
export type Role = "owner" | "admin" | "trainer" | "trainee";
export interface Actor {
  uid: string;
  owner: boolean;
  admin: boolean;
}
export type Profile = Record<string, unknown>;
export interface CreationDependencies {
  authorize(uid: string): Promise<Actor>;
  getProfile(uid: string): Promise<Profile | null>;
  createAuth(data: {
    uid: string;
    email: string;
    password: string;
    displayName: string;
  }): Promise<void>;
  createProfile(uid: string, data: Profile): Promise<void>;
  deleteAuth(uid: string): Promise<void>;
  timestamp(): unknown;
  cleanupFailed(uid: string): void;
  operationFailed?(
    uid: string,
    stage: string,
    code: string,
    trace: string[]
  ): void;
}

/**
 * Resolve authority from the native Auth identity and a server-owned profile.
 * @param {string} uid Auth user ID.
 * @param {object} identity Fresh Firebase Auth record.
 * @param {object|null} profile Fresh Firestore profile.
 * @return {Actor} The permitted administrative actor.
 */
export function actorFromRecords(
  uid: string,
  identity: {email?: string; disabled?: boolean},
  profile: Profile | null
): Actor {
  if (identity.disabled) {
    throw new HttpsError("permission-denied", "الحساب معطل.");
  }
  const fixedOwner = identity.email?.trim().toLowerCase() === OWNER_EMAIL;
  if (!fixedOwner && (!profile || profile.isBlocked === true)) {
    throw new HttpsError("permission-denied", "الحساب غير متاح.");
  }
  const owner = fixedOwner || profile?.role === "owner";
  const admin = owner || profile?.role === "admin";
  if (!admin) {
    throw new HttpsError(
      "permission-denied",
      "إنشاء الحسابات متاح للإدارة فقط."
    );
  }
  return {uid, owner, admin};
}

/**
 * Enforce the role ceiling before creating or granting an account.
 * @param {Actor} actor Authenticated administrator.
 * @param {string} role Requested role.
 */
export function assertCanAssign(
  actor: Actor,
  role: string
): asserts role is Role {
  if (!["owner", "admin", "trainer", "trainee"].includes(role)) {
    throw new HttpsError("invalid-argument", "الدور غير صالح.");
  }
  if (
    !actor.admin ||
    (!actor.owner && !["trainer", "trainee"].includes(role))
  ) {
    throw new HttpsError(
      "permission-denied",
      "منح صلاحيات إدارية متاح للمالك فقط."
    );
  }
}

/**
 * Whitelist and validate account fields; authority never comes from input.
 * @param {unknown} input Untrusted callable payload.
 * @return {object} Validated string fields.
 */
function parseInput(input: unknown): Record<string, string> {
  if (!input || typeof input !== "object" || Array.isArray(input)) {
    throw new HttpsError("invalid-argument", "بيانات الحساب غير صالحة.");
  }
  const data = input as Record<string, unknown>;
  const allowed = [
    "email",
    "password",
    "displayName",
    "role",
    "parentId",
    "unitType",
    "division",
    "affiliation",
    "maritalStatus",
    "recommendation",
    "requestId",
  ];
  if (Object.keys(data).some((key) => !allowed.includes(key))) {
    throw new HttpsError(
      "invalid-argument",
      "تتضمن البيانات حقول صلاحيات غير مسموحة."
    );
  }
  const result: Record<string, string> = {};
  for (const key of allowed) {
    if (data[key] !== undefined && typeof data[key] !== "string") {
      throw new HttpsError("invalid-argument", "نوع حقل غير صالح.");
    }
    result[key] =
      key === "password" ?
        (data[key] as string) || "" :
        ((data[key] as string) || "").trim();
  }
  result.email = result.email.toLowerCase();
  if (
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(result.email) ||
    result.email.length > 254 ||
    result.password.length < 8 ||
    result.password.length > 128 ||
    !result.displayName ||
    result.displayName.length > 100 ||
    !/^[A-Za-z0-9_-]{16,100}$/.test(result.requestId) ||
    allowed.some(
      (key) =>
        !["password", "email", "displayName", "requestId"].includes(key) &&
        result[key].length > 1000
    ) ||
    result.parentId.includes("/") ||
    result.parentId.length > 128
  ) {
    throw new HttpsError(
      "invalid-argument",
      "تحقق من الاسم والبريد وكلمة المرور ومعرّف الطلب."
    );
  }
  return result;
}

/**
 * Create Auth and profile records with safe retries and compensating cleanup.
 * @param {object} request Verified callable request.
 * @param {CreationDependencies} deps Server-only service adapters.
 * @return {Promise<object>} A confirmed account identifier.
 */
export async function handleCreateUser(
  request: {auth?: {uid: string}; data: unknown},
  deps: CreationDependencies
): Promise<{success: true; uid: string}> {
  const callerUid = request.auth?.uid;
  if (!callerUid) throw new HttpsError("unauthenticated", "سجّل الدخول أولًا.");
  const actor = await deps.authorize(callerUid);
  const input = parseInput(request.data);
  assertCanAssign(actor, input.role);
  if (input.email === OWNER_EMAIL && input.role !== "owner") {
    throw new HttpsError(
      "permission-denied",
      "بريد المالك محجوز لحساب المالك."
    );
  }
  const uid =
    "created_" +
    createHash("sha256")
      .update(callerUid + ":" + input.requestId)
      .digest("hex")
      .slice(0, 48);
  const {password, requestId, ...fields} = input;
  const requestHash = createHash("sha256")
    .update(JSON.stringify(fields))
    .digest("hex");
  const matches = (profile: Profile | null) =>
    profile?.createdByUid === callerUid &&
    profile?.creationRequestId === requestId &&
    profile?.creationRequestHash === requestHash;
  const existing = await deps.getProfile(uid);
  if (existing) {
    if (!matches(existing)) {
      throw new HttpsError(
        "already-exists",
        "معرّف الطلب مستخدم لبيانات مختلفة."
      );
    }
    return {success: true, uid};
  }
  if (input.parentId) {
    const parent = await deps.getProfile(input.parentId);
    if (
      !parent ||
      parent.isBlocked === true ||
      !["owner", "admin", "trainer"].includes(String(parent.role))
    ) {
      throw new HttpsError("invalid-argument", "المشرف المحدد غير صالح.");
    }
  }
  let created = false;
  let stage = "auth";
  try {
    await deps.createAuth({
      uid,
      email: input.email,
      password,
      displayName: input.displayName,
    });
    created = true;
    stage = "authorization";
    // A revoked role must not remain effective while Auth is being created.
    assertCanAssign(await deps.authorize(callerUid), input.role);
    stage = "profile";
    await deps.createProfile(uid, {
      ...fields,
      uid,
      photoUrl: "",
      fcmToken: "",
      isBlocked: false,
      level: 1,
      permissions: {
        canViewTrainings: true,
        canViewProgress: true,
        canViewCompetitions: true,
        canViewQuizzes: false,
      },
      createdByUid: callerUid,
      creationRequestId: requestId,
      creationRequestHash: requestHash,
      createdAt: deps.timestamp(),
    });
    return {success: true, uid};
  } catch (error) {
    const diagnostic = error as {code?: string; name?: string; stack?: string};
    deps.operationFailed?.(
      uid,
      stage,
      diagnostic.code ?? diagnostic.name ?? "unknown",
      diagnostic.stack?.split("\n").slice(1, 4) ?? []
    );
    if (created) {
      // A response may be lost after the profile was committed. Never remove that account.
      let committed = false;
      try {
        committed = matches(await deps.getProfile(uid));
      } catch {
        /* Retain the original error. */
      }
      if (committed) return {success: true, uid};
      try {
        await deps.deleteAuth(uid);
      } catch {
        deps.cleanupFailed(uid);
        throw new HttpsError(
          "internal",
          "تعذر إكمال الحساب وتنظيفه. راجع سجل الخادم قبل المحاولة مجددًا."
        );
      }
    }
    if (error instanceof HttpsError) throw error;
    const code = (error as {code?: string}).code;
    if (code === "auth/email-already-exists") {
      throw new HttpsError("already-exists", "البريد مستخدم بالفعل.");
    }
    if (code === "auth/uid-already-exists") {
      throw new HttpsError(
        "aborted",
        "الطلب قيد المعالجة؛ أعد المحاولة بنفس البيانات."
      );
    }
    throw new HttpsError(
      "internal",
      "تعذر إنشاء الحساب. لم تُمنح أي صلاحيات إضافية."
    );
  }
}
