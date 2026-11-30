import { createClient } from "@/lib/supabase/server";
import { requireUserId } from "@/lib/members/auth";
import {
  getCalendarMembers,
  getCalendarSources,
  getCalendarEvents,
  getEventAttendees,
  getEventDuties,
  getWeeklyDuties,
  getLogisticsHints,
  getConflictKeeps,
} from "@/lib/calendar/queries";
import { CalendarClient } from "@/components/calendar/calendar-client";
import { SyncTrigger } from "@/components/calendar/sync-trigger";

export default async function CalendarPage() {
  const supabase = await createClient();
  const userId = await requireUserId(supabase);

  // One round trip for everything that only needs the user id; only the
  // attendee lookup (keyed by event ids) has to wait for a prior result.
  const [{ data: me }, members, sources, events, conflictKeeps] = await Promise.all([
    supabase
      .from("family_members")
      .select("role, email")
      .eq("user_id", userId)
      .maybeSingle(),
    getCalendarMembers(),
    getCalendarSources(),
    getCalendarEvents(),
    getConflictKeeps(),
  ]);
  // Events are open to every family member, kids included; only calendar setup
  // (Settings) stays with the parents.
  const canManage = !!me;
  const currentMemberEmail = me?.email ?? null;
  const eventIds = events.map((e) => e.id);
  const [goingByEvent, dutiesByEvent, logistics, weeklyDuties] = await Promise.all([
    getEventAttendees(eventIds),
    getEventDuties(eventIds),
    getLogisticsHints(),
    getWeeklyDuties(),
  ]);

  // getCalendarMembers returns kids-first (Oscar, Sebastian, Andrew, Jenny);
  // the calendar reads better with adults first, so reverse for the chips and
  // agenda columns (Jenny, Andrew, Sebastian, Oscar).
  const calendarMembers = [...members].reverse();

  return (
    <>
      <SyncTrigger />
      <CalendarClient
        members={calendarMembers}
        sources={sources}
        events={events}
        goingByEvent={goingByEvent}
        dutiesByEvent={dutiesByEvent}
        weeklyDuties={weeklyDuties}
        logistics={logistics}
        conflictKeeps={conflictKeeps}
        canManage={canManage}
        currentMemberEmail={currentMemberEmail}
      />
    </>
  );
}
