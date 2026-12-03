"""Reviewed bounds of actual controls in the 412 × 842 reference captures.

These are widget/section bounds, not arbitrary centre points. The publisher
converts them to percentages so each outline scales with its screenshot.
"""
def region(x, y, width, height, label, text, shape='rounded', badge='left'):
    assert x >= 0 and y >= 0 and x + width <= 412 and y + height <= 842
    assert shape in ['rounded', 'pill', 'circle', 'rectangle']
    assert badge in ['left','right']
    return dict(x=x, y=y, width=width, height=height, label=label, text=text, shape=shape, badge=badge)

ANNOTATIONS = {
 'daily-expenses': [
  region(16,449,380,40,'Expense or income','Choose the direction of the money before entering the purchase.'),
  region(24,498,364,105,'Purchase details','Check the amount, category, payment method, date and note for this entry.'),
  region(16,789,380,41,'Save Entry','Save after reviewing the completed entry.', 'pill')],
 'multiple-entries': [
  region(16,142,380,42,'Batch total','Check the combined amount for every entry in the form.'),
  region(16,454,380,180,'Individual entry','This whole card belongs to one purchase. Its amount, category, date and note stay together.'),
  region(16,728,380,41,'Add Another Entry','Add the next purchase without reopening the form.')],
 'sms-logging': [
  region(24,274,364,47,'Transaction type','Check whether the suggestion describes an expense or income.'),
  region(24,339,364,66,'Suggested amount','Compare the detected amount with the original bank message.'),
  region(153,766,235,52,'Save Spend','Save the suggestion after reviewing its details.')],
 'receipt-attachments': [
  region(16,379,380,68,'Attach Bill or Invoice','Use this attachment area for the receipt belonging to the first purchase.'),
  region(16,789,380,41,'Save the entries','Save the reviewed entries after attaching the supporting bill.', 'pill')],
 'spending-analytics': [
  region(16,72,380,77,'Choose the period','Check the selected month or date range before interpreting the totals.'),
  region(270,329,122,33,'Breakdown tab','Switch from individual transactions to the category breakdown.'),
  region(120,467,172,172,'Category chart','Compare the category shares in the chart, then read their names and amounts below it.', 'circle')],
 'spending-calendar': [
  region(145,329,122,33,'Calendar tab','Open the date-based view of your recorded spending.'),
  region(23,397,238,40,'Calendar month','Use these arrows to inspect a different month.', badge='right'),
  region(134,479,46,55,'Select a day','This selected day shows its spending total. Choose a date to inspect that day.')],
 'monthly-budget': [
  region(16,75,188,40,'Budgets tab','Choose budget planning inside Plan.'),
  region(16,190,380,225,'Monthly overview','Review the total remaining amount and the category contributions.'),
  region(16,463,380,119,'Category progress','Read the category limit, amount used and remaining room on its card.')],
 'payment-reminders': [
  region(208,75,188,40,'Bills & Reminders tab','Switch from category budgets to bill planning.'),
  region(16,190,380,175,'Monthly bills estimate','Review scheduled commitments and use Add Bill from this card.'),
  region(267,467,115,31,'Mark Paid','Use this after the real bill payment has happened.', 'pill')],
 'notifications': [
  region(79,160,179,46,'Bill and due date','Read the bill name, amount and due status.'),
  region(308,163,73,36,'Mark Paid','Confirm the actual payment before marking the reminder paid.'),
  region(308,111,87,29,'Manage Bills','Open Bills & Reminders when you need to change or review the schedule.')],
 'trip-splits': [
  region(24,243,252,40,'Paid by','Choose the traveller who covered this bill.', badge='right'),
  region(24,324,270,39,'Split type','Choose Equal, Unequal or Percentage for the current bill.', badge='right'),
  region(24,404,364,225,'Participants','Only the selected people in this section share the expense.')],
 'placeholder-members': [
  region(32,147,225,33,'Add Member','Include a traveller by name before recording their share.', 'pill'),
  region(320,211,76,30,'Invite','Invite people to join the existing trip group.', 'pill'),
  region(16,444,380,273,'Existing members','Review the existing people before linking a joined account to the correct placeholder.')],
 'participant-groups': [
  region(31,357,350,33,'Combine Members','Organise a couple or family from the trip’s existing members.'),
  region(132,211,113,30,'Combined view','Review combined participant sets alongside the individual members.'),
  region(319,410,77,29,'Combine action','Use this additional entry point to organise existing members.')],
 'group-settlements': [
  region(16,85,380,210,'Your net balance','Read whether you should receive or pay overall.'),
  region(244,414,137,33,'Mark Received','Record this repayment only after the money has arrived.'),
  region(16,633,380,132,'Group repayment','Review the payer, recipient and amount before using Settle.')],
 'trip-mode': [
  region(289,44,107,24,'Trip Mode control','Review the active trip setting.', 'pill'),
  region(16,700,380,69,'Active-trip confirmation','This banner identifies the trip now kept close to the entry flow.'),
  region(182,765,48,48,'Add Expense','Start the next shared expense and check its payer and participants.', 'circle')],
 'group-photos': [
  region(334,781,57,48,'Photos tab','Open the photo vault for this Split group.'),
  region(16,64,380,82,'Photo window and storage','Read the 48-hour sharing window and the group’s storage usage.'),
  region(239,705,155,57,'Upload Photos','Choose photos to share with the group.')],
 'photo-boosts': [
  region(24,104,174,28,'Group capacity','Check the storage allowance before deciding whether more room is needed.', badge='right'),
  region(29,134,194,35,'Boost your group','Open the confirmation with the extra capacity, duration and remaining boosts.'),
  region(239,705,155,57,'Upload Photos','Return to uploading after reviewing the available space.')],
 'cloud-backup': [
  region(42,252,328,97,'Cloud Storage','Opt in if you want personal cloud backup.'),
  region(43,362,252,81,'Backup Frequency','Choose every change, weekly, every two weeks or monthly.', badge='right'),
  region(42,456,328,82,'Local Storage','Choose Local if you want to keep the personal ledger on this device.'),
  region(42,620,328,49,'Continue','Save the storage preference after reviewing your choice.')],
 'data-export': [
  region(32,336,154,45,'CSV tab','Choose the spreadsheet-friendly export format.'),
  region(214,336,173,45,'JSON tab','Choose a structured copy of the ledger records.'),
  region(20,469,372,49,'Download / Share CSV File','Save or share the file for the selected CSV format.')],
 'membership-plans': [
  region(35,218,320,80,'Yearly price and renewal','Read the price, billing term and renewal amount together.'),
  region(37,365,341,109,'Included benefits','Compare this plan’s listed benefits with the features you use.'),
  region(35,582,320,80,'Monthly option','Compare the monthly price and renewal terms with the yearly option.')],
 'family-finance': [
  region(185,76,170,33,'Family switch','Select Family to show participating household records.', 'pill'),
  region(16,196,380,132,'Family spending','Read consolidated household expenses for the selected month.'),
  region(16,76,169,33,'Personal switch','Return to your individual ledger.', 'pill')],
}
