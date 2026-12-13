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
  region(16,116,380,49,'Expense or income','Choose the direction of the money before entering the purchase.'),
  region(24,185,364,238,'Purchase details','Check the amount, category, payment method, date and note for this entry.'),
  region(16,789,380,41,'Save Entry','Save after reviewing the completed entry.', 'pill')],
 'multiple-entries': [
  region(16,68,380,45,'Batch total','Check the combined amount for every entry in the form.'),
  region(16,339,380,282,'Individual entry','This whole card belongs to one purchase. Its amount, category, date and note stay together.'),
  region(16,706,380,51,'Add Another Entry','Add the next purchase without reopening the form.')],
 'sms-logging': [
  region(22,239,368,51,'Transaction type','Check whether the suggestion describes an expense or income.'),
  region(23,359,366,61,'Suggested amount','Compare the detected amount with the original bank message.'),
  region(153,766,235,52,'Save Spend','Save the suggestion after reviewing its details.')],
 'receipt-attachments': [
  region(16,719,380,54,'Attach Bill or Invoice','Use this attachment area for the receipt belonging to this purchase.'),
  region(16,789,380,41,'Save the entries','Save the reviewed entries after attaching the supporting bill.', 'pill')],
 'spending-analytics': [
  region(16,56,380,46,'Choose the period','Check the selected month or date range before interpreting the totals.'),
  region(268,287,124,36,'Breakdown tab','Switch from individual transactions to the category breakdown.'),
  region(123,446,166,166,'Category chart','Compare the category shares in the chart, then read their names and amounts below it.', 'circle')],
 'spending-calendar': [
  region(144,297,124,35,'Calendar tab','Open the date-based view of your recorded spending.'),
  region(28,348,211,47,'Calendar month','Use these arrows to inspect a different month.', badge='right'),
  region(330,506,46,54,'Select a day','This selected day shows its spending total. Choose a date to inspect that day.')],
 'monthly-budget': [
  region(16,75,188,40,'Budgets tab','Choose budget planning inside Plan.'),
  region(16,187,380,230,'Monthly overview','Review the total remaining amount and the category contributions.'),
  region(16,475,380,108,'Category progress','Read the category limit, amount used and remaining room on its card.')],
 'payment-reminders': [
  region(208,75,188,40,'Bills & Reminders tab','Switch from category budgets to bill planning.'),
  region(16,180,380,134,'Monthly bills estimate','Review scheduled commitments and use Add Bill from this card.'),
  region(261,417,119,39,'Mark Paid','Use this after the real bill payment has happened.', 'pill')],
 'notifications': [
  region(24,145,260,65,'Bill and due date','Read the bill name, amount and due status.'),
  region(303,158,80,43,'Mark Paid','Confirm the actual payment before marking the reminder paid.'),
  region(302,110,91,30,'Manage Bills','Open Bills & Reminders when you need to change or review the schedule.')],
 'trip-splits': [
  region(24,227,270,69,'Paid by','Choose the traveller who covered this bill.', badge='right'),
  region(24,307,270,68,'Split type','Choose Equal, Unequal or Percentage for the current bill.', badge='right'),
  region(24,394,364,247,'Participants','Only the selected people in this section share the expense.')],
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
  region(16,663,380,117,'Group repayment','Review the payer, recipient and amount before using Settle.')],
 'trip-mode': [
  region(313,25,86,28,'Trip group','Review the active trip setting.', 'pill'),
  region(32,158,228,29,'Net status','See how much the group owes you.'),
  region(33,199,168,47,'Add Expense','Start the next shared expense and check its payer and participants.', 'pill')],
 'group-photos': [
  region(334,781,57,48,'Photos tab','Open the photo vault for this Split group.'),
  region(16,64,380,82,'Photo window and storage','Read the 48-hour sharing window and the group’s storage usage.'),
  region(239,705,155,57,'Upload Photos','Choose photos to share with the group.')],
 'photo-boosts': [
  region(24,104,174,28,'Group capacity','Check the storage allowance before deciding whether more room is needed.', badge='right'),
  region(29,134,194,35,'Boost your group','Open the confirmation with the extra capacity, duration and remaining boosts.'),
  region(239,705,155,57,'Upload Photos','Return to uploading after reviewing the available space.')],
 'cloud-backup': [
  region(42,309,328,85,'Cloud Storage','Opt in if you want personal cloud backup.'),
  region(42,491,328,50,'Personal expenses','The schedule applies to personal expenses.', badge='right'),
  region(42,407,328,72,'Local Storage','Choose Local if you want to keep the personal ledger on this device.'),
  region(42,558,328,52,'Save storage settings','Save the storage preference after reviewing your choice.')],
 'data-export': [
  region(32,336,154,45,'CSV tab','Choose the spreadsheet-friendly export format.'),
  region(214,336,173,45,'JSON tab','Choose a structured copy of the ledger records.'),
  region(20,469,372,49,'Download / Share CSV File','Save or share the file for the selected CSV format.')],
 'membership-plans': [
  region(35,218,320,96,'Yearly price and renewal','Read the price, billing term and renewal amount together.'),
  region(37,349,341,134,'Included benefits','Compare this plan’s listed benefits with the features you use.'),
  region(35,664,320,83,'Monthly option','Compare the monthly price and renewal terms with the yearly option.')],
 'family-finance': [
  region(185,76,170,33,'Family switch','Select Family to show participating household records.', 'pill'),
  region(16,196,380,132,'Family spending','Read consolidated household expenses for the selected month.'),
  region(16,76,169,33,'Personal switch','Return to your individual ledger.', 'pill')],
}

ANNOTATIONS['reminder-form'] = [
    region(20,224,372,55,'Name the bill','Use a short, recognisable name.'),
    region(20,292,372,54,'Optional amount','Skip this field when the amount is unknown.',badge='right'),
    region(20,390,312,82,'Repeat schedule','Choose the interval that matches the bill.'),
    region(20,485,372,69,'Next due date','Check the date against the provider’s terms.',badge='right'),
]
ANNOTATIONS['remember-multiple-credit-card-due-dates'] = [
    *ANNOTATIONS['reminder-form'][:2],
    region(208,390,104,38,'Monthly','The example has Monthly selected. Check each new statement for date changes.', 'pill'),
    ANNOTATIONS['reminder-form'][3],
]
ANNOTATIONS['remember-annual-subscription-renewals'] = [
    region(20,390,94,38,'One-Time','Use this for a single trial review.', 'pill'),
    region(118,435,74,37,'Yearly','Choose Yearly for predictable annual renewals. The sample currently shows Monthly.', 'pill','right'),
    region(20,485,372,69,'Review date','Choose a date before the cancellation cutoff.'),
    region(20,668,372,79,'Notes','Keep the actual renewal date here so it is distinct from the review date.',badge='right'),
]
ANNOTATIONS['split-hotel-bill-different-nights'] = [
    region(24,163,364,54,'Booking amount','Enter the cost of a single night or the whole booking according to the method you chose.'),
    region(24,254,268,41,'Paid by','Select the person who covered this charge.', 'pill','right'),
    region(97,335,85,40,'Unequal','Choose this for calculated person-night shares. The sample currently shows Equal.', 'pill'),
    region(24,416,364,224,'Guests','When entering a single night, include only guests who stayed that night.',badge='right'),
]
ANNOTATIONS['track-atm-withdrawals-and-cash-spending'] = [
    region(210,183,176,58,'Payment method','The example shows UPI. Change it to Cash for a wallet purchase.'),
    region(28,250,356,53,'Amount','Enter the price of the purchase, excluding unspent cash.',badge='right'),
    region(28,310,356,53,'Note','Add a clue such as parking or bus fare.'),
]
ANNOTATIONS['split-one-receipt-across-budget-categories'] = [
    region(16,68,380,47,'Check the total','Match this amount to the discounted receipt total.'),
    region(29,389,171,56,'Category','Choose a different category for each subtotal.'),
    region(29,449,355,52,'Amount','Enter only this category’s share of the bill.',badge='right'),
    ANNOTATIONS['multiple-entries'][2],
]
ANNOTATIONS['export-expenses-to-excel-without-duplicates'] = [
    region(20,246,372,72,'Check the export','Review the number of records and the totals before importing.'),
    region(20,333,182,51,'CSV','Use the spreadsheet tab rather than JSON.','rounded','right'),
    ANNOTATIONS['data-export'][2],
]

ANNOTATIONS['warranty-receipt'] = [
    region(29,309,354,48,'Note','Enter the product and seller so you can identify the purchase.'),
    region(16,524,380,68,'Attach Bill or Invoice','Upload the full invoice and check the item, date and total.',badge='right'),
    region(16,780,380,51,'Save Entry','Save the purchase and reopen it to check the attachment.', 'pill'),
]
