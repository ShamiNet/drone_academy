import {HttpsError} from "firebase-functions/v2/https";
interface Options {
  transport?: typeof fetch;
  now?: () => number;
  log?: (event: string, data: Record<string, unknown>) => void;
}
/** Internal transport metadata; never carries a key or provider body. */
class UpstreamFailure extends Error {
  /**
   * @param {number} status Sanitized HTTP status.
   * @param {string} kind Failure category.
   */
  constructor(
    readonly status: number,
    readonly kind: string
  ) {
    super(kind);
  }
}
/**
 * Build a bounded Google client with server-only credential failover.
 * @param {Function} getKeys Secret Manager access, deferred until a request.
 * @param {Options} options Injectable transport and sanitized event logging.
 * @return {Function} Read-only text generator.
 */
export function createGoogleGenerator(
  getKeys: () => string[],
  options: Options = {}
) {
  const transport = options.transport ?? fetch;
  const now = options.now ?? Date.now;
  const log = options.log ?? (() => undefined);
  let models: string[] = [];
  let modelsAt = 0;
  let preferredModel = "models/gemini-3.6-flash";
  const cooldown = new Map<number, number>();
  return async (
    prompt: string,
    structured: boolean,
    system?: string,
    preferredCredential = 0
  ) => {
    const keys = getKeys()
      .filter((key) => typeof key === "string" && key.trim().length > 20)
      .slice(0, 3);
    if (!keys.length) {
      throw new HttpsError(
        "failed-precondition",
        "لم تهيأ مفاتيح Google على الخادم."
      );
    }
    const deadline = now() + 68000;
    const order = keys
      .map((_, index) => index)
      .sort(
        (a, b) =>
          Number((cooldown.get(a) ?? 0) > now()) -
            Number((cooldown.get(b) ?? 0) > now()) ||
          Number(b === preferredCredential - 1) -
            Number(a === preferredCredential - 1) ||
          a - b
      );
    let last = new UpstreamFailure(503, "network");
    const request = async (slot: number, path: string, body?: unknown) => {
      const timeout = Math.min(body ? 18000 : 7000, deadline - now());
      if (timeout < 1000) throw new UpstreamFailure(504, "timeout");
      try {
        const response = await transport(
          "https://generativelanguage.googleapis.com/v1beta/" + path,
          {
            method: body ? "POST" : "GET",
            headers: {
              "x-goog-api-key": keys[slot],
              "Content-Type": "application/json",
            },
            body: body ? JSON.stringify(body) : undefined,
            signal: AbortSignal.timeout(timeout),
          }
        );
        if (!response.ok) throw new UpstreamFailure(response.status, "http");
        return await response.json();
      } catch (error) {
        if (error instanceof UpstreamFailure) throw error;
        const name = (error as {name?: string}).name;
        throw new UpstreamFailure(
          name === "TimeoutError" || name === "AbortError" ? 504 : 503,
          "transport"
        );
      }
    };
    if (!models.length || now() - modelsAt > 3600000) {
      for (const slot of order) {
        try {
          const catalog = await request(slot, "models?pageSize=1000");
          const candidates = (catalog.models ?? []).filter(
            (m: {name: string; supportedGenerationMethods?: string[]}) =>
              /^models\/gemini-[0-9.]+-flash(?:-lite)?$/.test(m.name) &&
              m.supportedGenerationMethods?.includes("generateContent")
          );
          candidates.sort((a: {name: string}, b: {name: string}) =>
            b.name.localeCompare(a.name, undefined, {numeric: true})
          );
          models = candidates.map((m: {name: string}) => m.name).slice(0, 3);
          if (!models.length) {
            throw new HttpsError(
              "failed-precondition",
              "لا يتوفر نموذج Flash مستقر لهذا المشروع."
            );
          }
          if (!models.includes(preferredModel)) preferredModel = models[0];
          modelsAt = now();
          break;
        } catch (error) {
          if (error instanceof HttpsError) throw error;
          last = error as UpstreamFailure;
          cooldown.set(slot, now() + 60000);
          log("Academy AI credential retry", {
            slot: slot + 1,
            status: last.status,
            operation: "models",
          });
        }
      }
    }
    if (models.length) {
      // One attempt per credential, at most three. Policy blocks never fail over.
      const currentOrder = [...order].sort(
        (a, b) =>
          Number((cooldown.get(a) ?? 0) > now()) -
            Number((cooldown.get(b) ?? 0) > now()) ||
          Number(b === preferredCredential - 1) -
            Number(a === preferredCredential - 1) ||
          a - b
      );
      for (let attempt = 0; attempt < currentOrder.length; attempt++) {
        const slot = currentOrder[attempt];
        const choices = preferredModel ?
          [preferredModel, ...models.filter((m) => m !== preferredModel)] :
          models;
        const model = choices[Math.min(attempt, choices.length - 1)];
        try {
          const result = await request(slot, model + ":generateContent", {
            ...(system ? {systemInstruction: {parts: [{text: system}]}} : {}),
            contents: [{role: "user", parts: [{text: prompt}]}],
            generationConfig: {
              temperature: 0.2,
              maxOutputTokens: 8192,
              ...(structured ? {responseMimeType: "application/json"} : {}),
            },
          });
          const candidate = result.candidates?.[0];
          if (!candidate || candidate.finishReason !== "STOP") {
            throw new HttpsError(
              "failed-precondition",
              "لم تُكمل Google الإجابة؛ قد يكون الطلب محجوبًا أو طويلًا. أعد صياغته أو قلّل حجمه."
            );
          }
          const text = (candidate.content?.parts ?? [])
            .filter((p: {thought?: boolean}) => !p.thought)
            .map((p: {text?: string}) => p.text ?? "")
            .join("");
          if (!text.trim()) {
            throw new HttpsError(
              "unavailable",
              "لم تصل إجابة صالحة من Google."
            );
          }
          cooldown.delete(slot);
          preferredModel = model;
          return {
            text,
            model: model.replace("models/", ""),
            credentialSlot: slot + 1,
          };
        } catch (error) {
          if (error instanceof HttpsError) throw error;
          last = error as UpstreamFailure;
          if (![401, 403, 404, 429, 500, 502, 503, 504].includes(last.status)) {
            throw new HttpsError(
              "failed-precondition",
              "رفضت Google صيغة الطلب؛ لم يُنفذ أي تعديل."
            );
          }
          cooldown.set(slot, now() + 60000);
          log("Academy AI credential retry", {
            slot: slot + 1,
            status: last.status,
            operation: "generate",
            model,
          });
        }
      }
    }
    if (last.status === 429) {
      throw new HttpsError(
        "resource-exhausted",
        "بلغت حصة Google حدها في المفاتيح المتاحة. انتظر ثم أعد المحاولة."
      );
    }
    if (last.status === 401 || last.status === 403) {
      throw new HttpsError(
        "failed-precondition",
        "تعذر توثيق مفاتيح Google المتاحة. راجع صلاحياتها وتفعيل الخدمة."
      );
    }
    throw new HttpsError(
      "unavailable",
      "تعذر الاتصال بـGoogle بعد المحاولات الاحتياطية. أعد المحاولة لاحقًا."
    );
  };
}
