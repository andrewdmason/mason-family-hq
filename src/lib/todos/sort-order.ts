import type { SupabaseClient } from "@supabase/supabase-js";
import type { TodoBucket } from "@/lib/todos/types";

/**
 * The sort_order that puts a new task at the top or bottom of the list it will
 * render in: the project's task list when it has a project (ordered across all
 * assignees), else the assignee's bucket. Shared by the app's createTask and
 * the agent API, so a task lands in the same place whoever adds it.
 */
export async function edgeSortOrder(
  supabase: SupabaseClient,
  target: {
    projectId: string | null;
    assigneeEmail: string;
    bucket: TodoBucket;
  },
  position: "top" | "bottom",
): Promise<number> {
  // Top wants the list's MIN (ascending), bottom its MAX (descending).
  const top = position === "top";
  let edgeQuery = supabase
    .from("todo_tasks")
    .select("sort_order")
    .is("completed_at", null)
    .is("deleted_at", null);
  edgeQuery = target.projectId
    ? edgeQuery.eq("project_id", target.projectId)
    : edgeQuery
        .eq("assignee_email", target.assigneeEmail)
        .eq("bucket", target.bucket);
  const { data: edge } = await edgeQuery
    .order("sort_order", { ascending: top })
    .limit(1)
    .maybeSingle();
  if (!edge) return 1;
  return (edge.sort_order as number) + (top ? -1 : 1);
}
