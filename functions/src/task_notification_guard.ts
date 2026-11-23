type RecordData = Record<string, unknown>;
type Loader = (path: string) => Promise<RecordData | undefined>;
const overdueTypes = ["task_overdue", "user_overdue"];
/** Validate current task state before queueing or delivering a task notice.
 * @param {Object} metadata Notification metadata.
 * @param {Function} load Current document loader, transactional when queueing.
 * @param {number} now Server time in milliseconds.
 * @return {Promise<boolean>} Whether the notice remains relevant.
 */
export async function taskNoticeAllowed(
  metadata: RecordData, load: Loader, now = Date.now()
): Promise<boolean> {
  const type = String(metadata.type ?? "");
  if (!["new_task", "task_progress", "task_completed", ...overdueTypes]
    .includes(type)) return true;
  const taskId = metadata.taskId;
  if (typeof taskId !== "string" || !taskId || taskId.includes("/")) return false;
  const task = await load(`tasks/${taskId}`);
  if (!task || task.isActive !== true) return false;
  if (!overdueTypes.includes(type)) return true;
  const progressId = metadata.progressId;
  if (typeof progressId !== "string" || !progressId ||
      progressId.includes("/")) return false;
  const progress = await load(`task_progress/${progressId}`);
  if (!progress || progress.taskId !== taskId ||
      !["pending", "in_progress"].includes(String(progress.status)) ||
      Number(progress.percent ?? 0) >= 100) return false;
  const deadline = progress.deadlineAt as {toMillis?: () => number} | undefined;
  if (typeof deadline?.toMillis !== "function" ||
      !Number.isFinite(deadline.toMillis()) ||
      deadline.toMillis() > now) return false;
  if (typeof task.startAtMillis === "number") return task.startAtMillis <= now;
  // Legacy scheduled tasks without a canonical timestamp fail closed.
  return !task.startDate;
}
