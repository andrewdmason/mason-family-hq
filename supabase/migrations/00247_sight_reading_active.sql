-- Sight Reading back on the stand.
--
-- The quick log (the website's and the Practice iPhone app's) shows a card for
-- every active piece, and the Sight Reading system piece (00020) had stopped
-- being one, so its card was gone. Active again, and out of the maintenance
-- rotation, it leads the list beside Technique. A no-op if it already is.
update pieces
set status = 'active', maintenance = false
where id = '00000000-0000-0000-0000-000000000002'
  and (status <> 'active' or maintenance);
