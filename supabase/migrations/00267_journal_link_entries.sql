-- Link entries: a post that is a link, shown as an embed (a post on X, a YouTube
-- video) or a preview card, with an optional note above it. Like quote entries
-- they have no AI engagement and are closed on save.
--
-- `entry_type` (migration 00048) is 'link' for these. The linked page's title
-- reuses `title`; `link_preview` holds what else was read from the page when it
-- was posted: { description, image_url, site_name }, each nullable. All three
-- columns are null for every other entry type.

ALTER TABLE journal_entries
  ADD COLUMN link_url text,
  ADD COLUMN link_note text,
  ADD COLUMN link_preview jsonb;
