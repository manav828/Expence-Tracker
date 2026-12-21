"""Editorial source for the static ExpenCircle feature guides.

Screens are actual app widgets populated with sample data. Control bounds and
annotation shapes are reviewed separately in guide_annotations.py.
"""
ARTICLES = []

def guide(slug, category, title, description, answer, film, scene, screenshot,
          steps, example, limits, faqs, related, frame='end.png'):
    ARTICLES.append(dict(slug=slug, category=category, title=title,
        description=description, answer=answer, film=film, scene=scene,
        screenshot=screenshot, steps=steps, example=example,
        limits=limits, faqs=faqs, related=related, frame=frame))

guide('daily-expenses', 'Daily money', 'Know what you spent, without mixing in your income',
 'Learn how ExpenCircle separates expenses from income, and how to record a purchase with its category, date and payment method.',
 'An expense records money you spent. Income records money you received. ExpenCircle keeps the two separate so a salary payment does not inflate your spending total.',
 '01-daily-money', 2, '01-daily-money-02',
 [('Start from Home','Tap the central + button. Choose Expense (Debit) for a purchase or Income (Credit) for money received.'),('Give the entry useful context','Enter the amount, then check the category, payment method and date. Add a recognisable note, such as Morning chai.'),('Check the spending view','Save the entry and open Analytics → Ledger for the matching period. Check that purchases appear in the spending total and income remains separate.')],
 ('A ₹40 chai and a ₹65,000 salary','Your spending is ₹40. Your salary is an income entry of ₹65,000. Adding the two together would hide the question you are trying to answer: how much did I spend?'),
 'The totals describe recorded transactions in the selected period. An unrecorded cash purchase cannot appear automatically.',
 [('Does income count as an expense?','No. Select Income (Credit) when recording money received; it is excluded from expense totals and expense category breakdowns.'),('Can I log cash?','Yes. Choose the appropriate payment method and enter the purchase manually.')],
 ['multiple-entries','spending-analytics','sms-logging'])

guide('multiple-entries','Daily money','Catch up on a whole day in one sitting',
 'Add multiple expenses in one ExpenCircle form. Review each row and the combined total before saving the batch.',
 'Add Another Entry gives each purchase its own row inside the same form. You can review the batch total and save several purchases without reopening the entry form each time.',
 '01-daily-money',3,'01-daily-money-03',
 [('Start with the first purchase','Open + from Home and fill in the first expense. Keep the note short and specific.'),('Add the rest of the day','Tap Add Another Entry for each additional purchase. Check each row’s date and payment method, especially when catching up on an earlier day.'),('Review once, save together','Read the total at the top, remove accidental extra rows, then use the Save Entries button. Open the ledger to find the purchases separately.')],
 ('Two purchases, one save','Morning chai is ₹40 and lunch is ₹180. The form total is ₹220. Saving the batch produces two ledger entries, so you can still find lunch by its note later.'),
 'A batch is a convenient entry flow. It does not combine distinct purchases into one transaction. Review amounts and dates before saving.',
 [('Do all rows have to use the same category?','No. Set the category and other details for each row.'),('Will the ledger show one combined purchase?','No. Saved purchases remain individual entries.')],
 ['daily-expenses','split-one-receipt-across-budget-categories','spending-analytics'])

guide('sms-logging','Daily money','Turn a bank SMS into a reviewed entry',
 'See how Android bank SMS suggestions reduce typing in ExpenCircle, and what to check before saving a detected purchase.',
 'On Android, supported bank messages can suggest an entry after you grant the required permission. Review the suggested amount and payment method, choose the category, and save when the details are right.',
 '01-daily-money',5,'01-daily-money-05',
 [('Enable it on your phone','Use the Android app and review its SMS permission request. Profile & Settings → Bank SMS logging also provides a sample-message tester.'),('Review the suggestion','Check the amount, date and payment method. Bank message formats vary, so a suggestion still needs your attention.'),('Add the context the bank cannot know','Choose the category and a useful note, then save. Check the ledger if you are unsure whether the payment is already recorded.')],
 ('Less typing after lunch','A supported ₹450 debit message can prefill the amount. You decide whether it belongs under Food & Dining and whether the note should say Team lunch.'),
 'SMS detection runs on Android. This browser walkthrough shows a sample suggested-entry screen; it does not demonstrate receiving a real bank SMS. Detection depends on permission and a supported message format.',
 [('Does the web app read phone messages?','No. Phone SMS detection is an Android feature.'),('Can I correct a suggestion?','Yes. Review the proposed entry and adjust its details before saving.')],
 ['daily-expenses','multiple-entries','data-export'])

guide('receipt-attachments','Daily money','Keep the receipt with the purchase',
 'Attach a bill or invoice to an ExpenCircle expense so the supporting details are easier to find later.',
 'The Bill & Receipt area lets you attach a supporting file while recording a purchase. It keeps the document close to the transaction you will search for later.',
 '01-daily-money',4,'01-daily-money-04',
 [('Record the purchase','Enter the amount, category and payment method as usual. Add a note that identifies the purchase.'),('Attach the supporting bill','Use Attach Bill or Invoice in the relevant entry. Choose a photo or file using the options available on your device.'),('Review it with the transaction','Save the entry and use the ledger to find it later. Open its details when you need the attached document.')],
 ('Remember what was in a large shop','A ₹1,250 shopping entry tells you the total. Its attached receipt helps you check the item details when you need them, without turning the ledger note into a long item list.'),
 'An attachment is supporting evidence. It does not mean ExpenCircle automatically reads every item or extracts totals from a receipt.',
 [('Does attaching a receipt create an automatic item breakdown?','No. Enter and check the transaction details yourself.'),('Can I still save without a receipt?','Yes. Bill & Receipt is optional.')],
 ['multiple-entries','keep-receipts-for-warranty-claims','data-export'])

guide('spending-analytics','Understand spending','Find the categories taking the biggest share',
 'Read ExpenCircle’s spending ledger and category breakdown using a selected period, with income kept outside expense totals.',
 'Analytics brings the ledger and category breakdown together for a selected period. Start with the recorded expense total, then inspect the categories and purchases behind it.',
 '02-understand-spending',4,'02-understand-spending-04',
 [('Set the period first','Open Analytics and choose the month or an available date range. Read the selected dates before interpreting a total.'),('Look for the largest category','Open Breakdown. Compare the category amounts, not only the coloured chart segments.'),('Return to the evidence','Switch to Ledger and inspect the purchases behind a category. Search a note when you need to identify a particular transaction.')],
 ('A useful question for next month','If Home is your largest category, inspect the entries before deciding it is a problem. A one-off household purchase and a recurring cost call for different decisions.'),
 'Analytics covers recorded data in the selected scope and period. Expense charts exclude income. Available date-range controls can depend on your membership.',
 [('Does the chart include salary?','No. Income is separate from expense totals and category spending.'),('Why did the total change when I changed the dates?','The period determines which recorded transactions are included.')],
 ['spending-calendar','monthly-budget','family-finance'])

guide('spending-calendar','Understand spending','See which days carried the spending',
 'Use ExpenCircle’s spending calendar to spot busy spending days and inspect the entries behind a selected date.',
 'The spending calendar places recorded expenses on their dates. It helps you spot busy days, then inspect what happened on a particular day.',
 '02-understand-spending',3,'02-understand-spending-03',
 [('Open Analytics → Calendar','Choose the calendar view and check the month. Use the period controls to move to the dates you want to understand.'),('Look for spending days','Compare the daily indicators. A large spending day is a place to investigate, rather than a judgement about whether the purchase was necessary.'),('Inspect the entries','Select a day and read the transactions behind its total. Use notes and categories to distinguish a regular pattern from a one-off purchase.')],
 ('A large weekend total','Several purchases made on a Saturday may explain a weekly spike. Seeing their dates together helps you plan the next shopping trip with more context.'),
 'The calendar depends on the transaction dates you enter. Calendar access is a Plus benefit; check the current membership screen for availability.',
 [('Is the calendar a separate set of transactions?','No. It is a date-based view of the ledger.'),('What if I enter yesterday’s purchase today?','Use the purchase date in the entry so it appears on the intended day.')],
 ['spending-analytics','multiple-entries','find-no-spend-days-in-calendar'])

guide('monthly-budget','Plan the month','Give a category a clear monthly limit',
 'Set an ExpenCircle category budget, compare recorded spending with the limit and understand near-limit alerts.',
 'A category budget compares recorded monthly spending with a limit you choose. It gives your next purchase some context by showing how much of that limit has already been used.',
 '03-budgets-and-bills',1,'03-budgets-and-bills-01',
 [('Open Plan → Budgets','Review the existing categories before setting a new limit. Pick a category that answers a useful question, such as how much room remains for food this month.'),('Set a realistic amount','Use the budget action and enter a monthly limit for the category. Base the amount on your recorded spending and what you can reasonably change.'),('Check before the next purchase','Return to the progress card during the month. Budget alerts appear when recorded spending is near or over its limit.')],
 ('₹2,500 for food','If recorded food spending reaches ₹2,000, you have used 80% of the budget and ₹500 remains. A near-limit alert is a prompt to review the plan before spending more.'),
 'Budgets track recorded expenses; they do not stop a bank payment or reserve money. Near-limit alerts start at 80%. A Family view uses the selected household scope.',
 [('Does income use up a spending budget?','No. Budget progress is based on expenses.'),('Will a budget block my purchase?','No. It provides visibility and an alert, not a payment restriction.')],
 ['payment-reminders','notifications','family-finance'])

guide('payment-reminders','Plan the month','Keep the next bill in view',
 'Use ExpenCircle payment reminders to organise due dates, review monthly commitments and mark a bill paid after payment.',
 'Bills & Reminders keeps upcoming, completed and paused reminders together. Home can also surface upcoming bills, so the next due date is visible without searching through the app.',
 '03-budgets-and-bills',3,'03-budgets-and-bills-03',
 [('Open Plan → Bills & Reminders','Review Upcoming, Completed and Paused. Start with the bills that need attention soon.'),('Set the amount and due date','Use Add Bill, enter a recognisable bill name, choose its schedule and check the next due date.'),('Act when the bill is paid','Pay through your normal payment method, then mark the reminder paid. Use the next due date and completed list to keep the record understandable.')],
 ('Internet and rent','An internet reminder for ₹799 tomorrow and rent for ₹15,000 later in the month give you a clearer picture of upcoming commitments. The monthly estimate describes scheduled bills, not payments already made.'),
 'A reminder does not pay the bill automatically. Recurring-reminder access can depend on membership. Home reminder dismissal only removes its banner from Home.',
 [('Does Mark Paid transfer money?','No. Make the actual payment first.'),('Can I review old reminders?','Use the Completed and Paused tabs in Bills & Reminders.')],
 ['monthly-budget','notifications','daily-expenses'])

guide('notifications','Plan the month','Find the alerts that need your attention',
 'Understand ExpenCircle’s notification screen for due bills, budget alerts and app updates, with direct routes to the relevant feature.',
 'The bell opens a full notification screen with bill reminders, budget alerts and app updates. It gathers the next actions in one place so you can review them together.',
 '08-notifications',1,'08-notifications-01',
 [('Open the bell','Use the bell in the app header. Review the alert sections rather than treating every badge as the same kind of message.'),('Take the relevant next action','For a bill, confirm whether it has been paid. For a budget alert, inspect the spending and the monthly limit.'),('Keep updates separate','Read app updates and offers when useful. Follow a relevant action or dismiss a message you no longer need.')],
 ('One short check-in','Before the weekend, review tomorrow’s bill and a category at 80% of its budget from the same screen. Open the relevant feature when you need more detail.'),
 'The in-app centre is separate from device notification permission. A visible in-app alert does not guarantee that a push or system notification was delivered.',
 [('When does a budget become an alert?','The centre includes budgets at or above 80% and those over their limit.'),('Does the bell open a popup?','It opens the app’s dedicated Notifications screen.')],
 ['payment-reminders','monthly-budget','spending-analytics'])

guide('trip-splits','Shared trips','Split each bill between the people who joined',
 'Learn equal, unequal and percentage splitting in ExpenCircle, including bills shared by only some members of a trip.',
 'A Split group can include everyone on the trip, while each expense includes only its actual participants. Choose the payer and use equal amounts, individual amounts or percentages for that bill.',
 '04-shared-trips',2,'04-shared-trips-02',
 [('Open the trip’s expense form','Enter the bill title and total. Choose who paid, even when someone else is recording the bill.'),('Choose the participants','Include only the people who took part. A member can stay in the trip group without sharing every activity.'),('Choose how to divide it','Use Equal for matching shares, Unequal for individual amounts, or Percentage for proportional shares. Check the total before saving.')],
 ('A cab for four, dinner for three','An ₹800 cab shared by four costs ₹200 each. A ₹1,200 dinner shared by three costs ₹400 each. Exclude the fourth traveller from dinner instead of charging them for an activity they skipped.'),
 'The walkthrough’s saved sample trip has both existing bills shared by four. The three-person dinner here is a worked example explaining participant selection, not a claim about that sample’s saved balance.',
 [('Must every member share every bill?','No. Select the participants for each expense.'),('Can I enter different shares?','Yes. Use Unequal amounts or Percentage when equal shares do not fit.')],
 ['placeholder-members','participant-groups','group-settlements'])

guide('placeholder-members','Shared trips','Start the trip before everyone has joined',
 'Use named placeholder members in ExpenCircle Split groups, then link a joined account so earlier shares remain attached to the right person.',
 'A placeholder lets you include someone by name before they join ExpenCircle. When their account joins, link it to that existing member so you preserve the trip’s earlier allocation.',
 '04-shared-trips',3,'04-shared-trips-03',
 [('Include the traveller by name','Add the person before recording shared expenses. Use names everyone can distinguish.'),('Allocate their share normally','Include that named member in the bills they shared, even while they have not joined with an account.'),('Link after joining','Invite the person and use the available assignment flow to link their joined account to the correct placeholder. Review the member and earlier balances afterward.')],
 ('A friend joins after the first dinner','You can include Priya in the first bill by name. When Priya joins the group, linking the account preserves the meaning of those earlier shares instead of introducing a second Priya.'),
 'Link the correct account and placeholder. A similar display name alone is not enough to identify a person. Member-management actions depend on the group permissions.',
 [('Should I add a second person with the same name?','Use the placeholder-linking flow for the existing person to avoid confusing duplicate members.'),('Can a placeholder share expenses before joining?','Yes. That is what the named member is for.')],
 ['trip-splits','participant-groups','group-settlements'])

guide('participant-groups','Shared trips','Select the same couple or family more easily',
 'Organise ExpenCircle Split members into participant groups, while keeping control of who shares an individual expense.',
 'Participant groups organise people who commonly travel together, such as a couple or family. They make repeated selection easier while individual people remain part of the trip.',
 '04-shared-trips',3,'04-shared-trips-03',
 [('Start with individual members','Make sure each traveller exists in the group. Use placeholders if someone has not joined yet.'),('Organise a recurring set','Use the member combination controls for a couple or family that often participates together. Give the set a clear name.'),('Check each expense’s participants','Use the set to reduce repeated selection, then expand it when only part of that set joined an activity. Review individual participation before saving.')],
 ('Two couples and a solo traveller','The two couples are useful recurring sets for a trip. If only one person from a couple joins a museum visit, select the individual participants for that bill rather than assuming the whole couple attended.'),
 'A participant group is an organising tool. It does not mean every person in it must share every expense. Review the individual selections for mixed activities.',
 [('Can only one person from a couple share a bill?','Yes. Review and adjust the individual participants for that expense.'),('Does this replace individual members?','No. Individual people remain part of the trip.')],
 ['trip-splits','group-settlements','placeholder-members'])

guide('group-settlements','Shared trips','Turn shared bills into understandable repayments',
 'Read ExpenCircle Split balances, use debt simplification and combined settlement options, and record a repayment after it happens.',
 'Settle shows outstanding balances from the group’s recorded expenses and repayments. Debt simplification can reduce repayment steps, and combined settlement supports people who settle together.',
 '04-shared-trips',4,'04-shared-trips-04',
 [('Review the recorded bills first','Confirm that the payers, participants and shares are right. A settlement can only be as useful as the expenses behind it.'),('Read Settle','Check who owes and who should receive money. Use the available simplified or combined view when it matches how the group wants to pay.'),('Record an actual repayment','Transfer the money through your chosen payment method, then record the settlement. Confirm that the remaining balance changes as expected.')],
 ('The sample trip’s ₹2,000 total','You paid ₹1,200 and Priya paid ₹800. Four people each owe ₹500 overall. Your net balance is +₹700, Priya’s is +₹300, and Dev and Aarav each owe ₹500. Simplification changes payment routes, not those net balances.'),
 'Recording a settlement does not move money automatically. Review combined-settlement membership so the person handling a family’s repayment understands whose balance is included.',
 [('Does simplifying debt change everyone’s share?','No. It changes the suggested repayment routes while preserving net balances.'),('When should I record a settlement?','After the real payment has happened.')],
 ['trip-splits','participant-groups','trip-mode'])

guide('trip-mode','Shared trips','Keep the current trip close at hand',
 'Use ExpenCircle Trip Mode to keep an active Split group easy to return to while recording shared travel expenses.',
 'Trip Mode keeps an active Split group close to the expense-entry flow. It is useful during a trip when several shared purchases belong to the same group.',
 '04-shared-trips',5,'04-shared-trips-05',
 [('Open the group you are travelling with','Check its name and members before making it your active trip.'),('Enable Trip Mode','Use the group’s Trip Mode control. Look for the active status so you know which group will be close to the next entry.'),('Check the destination of each bill','When recording expenses, confirm the group, payer and participants. Review or disable the active trip when the holiday is over.')],
 ('Several small travel costs','Breakfast, a station cab and a shared dinner can all belong to the same Jaipur weekend. Keeping that group handy saves repeated navigation while you still decide who shared each bill.'),
 'Trip Mode is a navigation convenience. It does not determine the payer or decide who participated in an activity.',
 [('Does Trip Mode split every purchase automatically?','No. Review each expense and its participants.'),('Should I leave an old trip active?','Review the active group when the trip ends so future entries go to the intended place.')],
 ['trip-splits','group-photos','group-settlements'])

guide('group-photos','Shared trips','Share the trip photos while everyone is together',
 'Use ExpenCircle’s group Photo Vault to share trip photos, understand the 48-hour window and download the images you want to keep.',
 'The group Photo Vault brings trip pictures into the same group as the shared expenses. Photos have a 48-hour sharing window, so save the pictures you want to keep before that window ends.',
 '04-shared-trips',6,'04-shared-trips-06',
 [('Open the group’s Photos tab','Check that you are sharing with the intended trip members.'),('Review the allowance','Read the storage indicator before uploading. The group creator’s plan determines the base allowance.'),('Upload, view and save','Use Upload Photos, then view the shared images. Download the ones you want to keep before their 48-hour sharing window expires.')],
 ('A short shared handoff','After sightseeing, travellers can put their pictures in the trip group and save the ones they like. The vault supports a temporary exchange rather than a permanent photo archive.'),
 'Photo sharing is available to Free users too. The creator’s allowance is 1 GB on Free and 2 GB on paid plans. Storage allowance and upload expiry are separate: extra capacity does not make photos permanent.',
 [('Are trip photos stored forever?','No. Each upload has a 48-hour sharing window.'),('Who sets the group’s base allowance?','It follows the group creator’s plan.')],
 ['photo-boosts','trip-mode','collect-trip-photos-without-losing-them-in-chat'])

guide('photo-boosts','Shared trips','Add temporary photo room to a busy trip',
 'Understand ExpenCircle group photo boosts: temporary capacity, included paid-plan boosts and why extra room does not extend photo expiry.',
 'A group photo boost adds 5 GB of temporary space for 48 hours. An eligible paid member can boost the group even when its creator is on Free, subject to their remaining included allowance.',
 '09-photo-boosts',2,'09-photo-boosts-02',
 [('Review the vault’s capacity','Check how much space the group is using and whether the next set of uploads needs extra room.'),('Choose Boost your group','Use the available boost action. Read the confirmation for capacity, duration and your remaining included boosts.'),('Confirm when it is useful','Apply the boost for the intended group. Save wanted photos before their individual sharing windows expire.')],
 ('A Free-created group can still get help','The group creator may use Free while another traveller has a paid plan. That eligible traveller can use an included boost for the group, so the creator does not have to change plans just for that upload session.'),
 'Paid accounts receive five included boosts per paid year. A boost is +5 GB for 48 hours. The screenshot shows the boost action before applying it. Read the live confirmation before using an allowance; this guide does not promise an unimplemented per-GB purchase.',
 [('Does a boost extend photo lifetime?','No. Temporary capacity and each upload’s expiry are different.'),('Are Family boosts pooled?','No. Paid Family members have their own individual benefit allowance.')],
 ['group-photos','membership-plans','trip-splits'], frame='start.png')

guide('cloud-backup','Your data','Choose when personal entries back up to Cloud',
 'Understand ExpenCircle’s local-first personal ledger, manual Cloud opt-in and every-change, weekly, two-weekly or monthly backup schedules.',
 'Personal entries are local-first. Cloud backup is a choice you enable, with an every-change, weekly, two-weekly or monthly schedule and a Back up now action when available.',
 '06-your-data',1,'06-your-data-01',
 [('Open the storage setting','Go to Profile & Settings and open the Local/Cloud storage option. Read its personal-expenses scope.'),('Choose Local or opt in to Cloud','Local keeps the personal ledger on the device. Cloud requires signing in. If you choose Cloud, select the backup frequency that fits how you use the app.'),('Check the last backup','Use Back up now when you want an immediate backup and review the last-backup status. A schedule is checked while the app runs or resumes; do not assume a closed app is continuously backing up.')],
 ('A weekly check-in','Someone who records expenses on one phone can keep working locally, then let the app perform a due weekly backup when it is open and connected. A manual backup before changing devices gives a clearer checkpoint.'),
 'This setting covers personal expenses. Shared Split and Family data use their connected services. The video shows the choice screen with sample local data; it does not claim a completed cloud upload.',
 [('Is Cloud automatically enabled at login?','No. Personal Cloud storage requires an explicit choice.'),('What schedules are available?','Every change, weekly, every two weeks and monthly.')],
 ['data-export','daily-expenses','family-finance'])

guide('data-export','Your data','Take a copy of your ledger with you',
 'Export ExpenCircle ledger data as CSV for spreadsheet review or JSON for a structured copy, using the app’s export screen.',
 'Export Ledger Data provides CSV for spreadsheet review and JSON for a structured copy of ledger records. Choose the format based on what you want to do with the file.',
 '06-your-data',2,'06-your-data-02',
 [('Open Export Ledger Data','Find it under Profile & Settings. Read the export options before downloading.'),('Choose the format','Use CSV for a table you can inspect in a spreadsheet. Use JSON for structured records including transaction fields.'),('Save somewhere you recognise','Download or share the file using your device’s available options. Open the result to check its contents and dates before relying on it.')],
 ('Review spending in a spreadsheet','A CSV can help you sort and review recorded entries outside the app. A JSON copy is useful when you want the structured fields rather than a spreadsheet presentation.'),
 'Export produces a file; it is not an automatic Google Sheets connection. Do not assume that exporting JSON alone provides a restore or import workflow. In Family scope, export access follows the visible, permitted ledger.',
 [('Does this update Google Sheets automatically?','No. It exports a file you can use separately.'),('Which format should I choose?','CSV is easier for spreadsheet review. JSON preserves structured ledger fields.')],
 ['cloud-backup','spending-analytics','daily-expenses'])

guide('membership-plans','Membership','Choose a plan around the features you will use',
 'Understand ExpenCircle Free, Personal and yearly Family membership, launch pricing, individual benefits and group photo allowances.',
 'Free covers the core tracking and sharing flow. Personal adds individual Plus benefits. Yearly Family gives each invited member their own Personal-level benefits rather than a pooled allowance.',
 '07-membership',1,'07-membership-01',
 [('Start with what you already use','Core expense recording, budgets and splitting are available on Free. Every plan includes automatic expense logging from supported bank SMS on Android. Group photos are also available, with the creator’s Free storage allowance.'),('Compare Personal benefits','Review calendar and custom-date access, recurring reminders, 2 GB per created Split group and five included photo boosts per paid year.'),('Consider Family for individual access','Yearly Family starts with the main member and adds invited members by email. Each paid member gets their own features and allowances. Review the live checkout details before confirming payment.')],
 ('One additional family member','At the configured launch price, the yearly base is ₹399 and one additional member is ₹349, giving ₹748 per year for two people. Personal is ₹59 monthly or a launch ₹399 yearly, with ₹599 shown as the regular yearly reference.'),
 'Prices and eligibility can change in the live app. Family is yearly and benefits are individual, including 2 GB per created group and five boosts per paid year. Trial rewards and offers depend on account eligibility; they are not guaranteed to every visitor.',
 [('Is the Family allowance shared across members?','No. Each paid member gets individual Personal-level features.'),('Is photo sharing paid-only?','No. Free users can share photos too, within the group’s allowance and expiry window.')],
 ['family-finance','spending-calendar','photo-boosts'])

guide('family-finance','Family finance','Use the same familiar screens for your household',
 'Use ExpenCircle’s Home Personal/Family switch for consolidated spending, member budgets, transfers and private transaction amounts in household totals.',
 'The Personal/Family switch on Home changes the data scope of the familiar app screens. Family shows participating household records together; Personal returns to your own ledger.',
 '05-family-finance',1,'05-family-finance-01',
 [('Choose Family on Home','Use the Personal/Family switch after joining a household. Check the active view before interpreting a total or adding an entry.'),('Review the household using familiar tabs','Home, Analytics and Plan use the Family scope. Inspect recorded shared expenses and private spending totals, then review household, category or member budgets according to your role.'),('Separate transfers from earning','Record money passed between household members as a family transfer. It is useful to the sender and recipient but does not create extra household income or expense.')],
 ('Priya buys ₹3,000 of groceries','Priya’s personal dashboard shows ₹3,000 of her spending. The Family dashboard counts the same participating transaction once as household spending. If a family member transfers money to Priya, that internal transfer is separate from the grocery expense and from household earnings.'),
 'Hidden transactions contribute to full-month totals under Private spending while their details stay private. The daily ledger and calendar show shared details; partial-month ranges exclude private monthly amounts and show a coverage note. Totals can still reveal spending changes. Coverage depends on participating members and shared data. This guide uses sample household data in the current UI; live multi-account household testing is still pending.',
 [('Does hiding a transaction lower the monthly household spending total?','No. Its amount remains in the full-month Private spending total while its details are withheld. Daily and partial-month views have different coverage, explained on screen.'),('What happens with two earning members?','Their shared external income contributes to household income. Transfers between them are kept separate to avoid double counting.')],
 ['monthly-budget','membership-plans','spending-analytics'])

# Practical questions use existing, reviewed screen captures and video chapters.
def problem(slug, screen, title, description, answer, steps, example, limits, faqs, related, discussion):
    source = next(a for a in ARTICLES if a['slug'] == screen)
    ARTICLES.append(dict(source, slug=slug, screen=screen, category='Everyday problems',
                         title=title, description=description, answer=answer, steps=steps,
                         example=example, limits=limits, faqs=faqs, related=related,
                         discussion='https://www.reddit.com/r/' + discussion))

problem('track-small-upi-payments-without-sms', 'multiple-entries',
    'How do I track small UPI payments when I get no SMS?',
    'Use your UPI history to catch missed chai, snack and auto payments in one sitting, without counting purchases twice.',
    'Open the payment history in each UPI app you used today. Compare successful purchases with the same date in ExpenCircle’s Ledger. Enter only the missing purchases together using Add Another Entry. You can do this even if you never received a bank alert.',
    [('Start with the last day you checked', 'If you missed several days, work through one date at a time. Leave failed and pending payments aside. A transfer between your own accounts is not a purchase.'),
     ('Match before you add', 'Compare the amount, date and recipient against saved entries. Two ₹40 payments to the same stall could be separate visits. Check their times in the payment app before deciding.'),
     ('Save one batch', 'Tap +, choose Expense and enter the first missing item. Choose UPI as the payment method and add a short note if the recipient name is unclear. Tap Add Another Entry for each remaining purchase. Check the total before saving.')],
    ('Why a ₹215 day needs only ₹95 of new entries', 'Your history shows ₹35 for tea, ₹120 for lunch and ₹60 for an auto. Lunch is already in the Ledger. Enter tea and the auto separately. The form should show ₹95. After saving, the three purchases together account for ₹215.'),
    'A missing SMS gives an SMS reader nothing to process. ExpenCircle cannot reconstruct a missing payment from the amount you usually spend. Check the original payment record if you are unsure.',
    [('Can I enter one daily UPI total?', 'You can, but then food and travel end up in one category. Separate entries let you compare them later.'),
     ('What if a bank alert arrives later?', 'Check whether you already saved the purchase before accepting a suggestion. Compare the recipient and date as well as the amount.')],
    ['multiple-entries','sms-logging','spending-calendar'], 'personalfinanceindia/comments/1uhy8u2/')

problem('where-did-my-upi-money-go', 'spending-analytics',
    'Where did my UPI money go this month?',
    'Find out whether food delivery, quick commerce or travel explains the jump in spending. Compare the same number of days and check the purchases behind each total.',
    'UPI tells you how you paid. To see what you bought, open Analytics, choose a date range and look at Expense Breakdown. Check the largest categories against the Ledger before deciding which habit to change.',
    [('Choose a fair comparison', 'On the 12th, compare the first 12 days of this month with the first 12 days of last month. A full previous month makes a partial month look deceptively cheap.'),
     ('Look for the biggest change', 'Write down each large category total for both periods. Subtract the earlier amount from the later one. Rent may be your biggest expense while delivery accounts for most of the increase.'),
     ('Check the orders behind the change', 'Review the category in the Ledger. Count purchases and check their notes. If supermarket orders and takeaway share a category, separate them consistently before setting a monthly category budget in Plan.')],
    ('Eight orders or more expensive meals?', 'Last period you ordered four meals at ₹250 each. This period you ordered eight at ₹225. The average meal got ₹25 cheaper, yet spending rose from ₹1,000 to ₹1,800. One fewer ₹225 order would bring that second total to ₹1,575.'),
    'The chart reflects recorded expenses across payment methods. If you want a UPI-only figure, check the payment method on the underlying entries. Missing records and duplicate purchases can distort the comparison.',
    [('Why does the biggest slice change when spending stays the same?', 'A slice shows a percentage of total expenses. A ₹1,000 category is 25% of ₹4,000 but only 20% of ₹5,000. Compare rupees first.'),
     ('Should I put every delivery app in one category?', 'Choose categories by what you want to understand. A grocery order and a restaurant meal can serve different purposes even when the same app delivers both.')],
    ['spending-analytics','monthly-budget','track-small-upi-payments-without-sms'], 'personalfinanceindia/comments/1vxxfld/')

problem('split-trip-costs-couples-kids-solo-travellers', 'trip-splits',
    'How do you split a trip between couples, children and solo travellers?',
    'Work through a six-person holiday with one family, a couple and a solo traveller. See who owes what when only three people take a cab.',
    'List each traveller separately, including children who need a share. Choose participants for each bill, then combine people who settle together. This keeps a family of three from paying the same as one solo traveller on a per-person bill.',
    [('Count people before payers', 'Add a placeholder for anyone without an account. Agree whether children pay a full share, a smaller amount or nothing for each activity. Use Combine Members for people who want one settlement.'),
     ('Enter the shared meal', 'Asha pays ₹3,600 for six equal meals. Choose Asha as payer and include all six. Her family of three accounts for ₹1,800, the couple ₹1,200 and the solo guest ₹600.'),
     ('Split the cab separately', 'The solo guest pays ₹900 for a ride with one adult from each household. Select just those three riders. Each owes ₹300 for the cab. Leave the other three travellers out of this expense.')],
    ('Check the final balance before anyone pays', 'Asha’s household paid ₹3,600 and used ₹2,100, so it should receive ₹1,500. The couple used ₹1,500 and paid nothing. The solo guest used ₹900 and paid ₹900. The couple can settle with Asha’s household in one payment.'),
    'Equal shares work when everyone agrees on the same price. For two ₹500 adult tickets and a ₹200 child ticket, use unequal amounts. Check that the selected shares add up to ₹1,200.',
    [('Does every child need a login?', 'No. A placeholder lets you include a traveller in the calculation without requiring them to join.'),
     ('Should the payer be included automatically?', 'Include the payer in the split only if they benefited. Someone can pay for other people’s tickets without owing a share themselves.')],
    ['placeholder-members','participant-groups','group-settlements'], 'TravelHacks/comments/1ffutfr/')

problem('hide-gift-in-shared-family-budget', 'family-finance',
    'How can I keep a gift private in a shared family budget?',
    'Keep a surprise purchase out of shared transaction details while still accounting for the money in your family’s monthly spending.',
    'When entering a gift in ExpenCircle, expand Receipt & privacy and turn on Hide this transaction before saving. You retain the details in Personal. The amount still contributes to the full family monthly total.',
    [('Agree on the shared number', 'Decide together whether personal purchases count toward household spending. Hidden entries still count in the monthly figure, so everyone needs to understand why the shared list can add up to less.'),
     ('Record the gift once', 'Enter the purchase under the person who paid. Enable Hide this transaction and save. Do not add a second family expense for the same gift.'),
     ('Check a full calendar month', 'Switch from Personal to Family on Home and select the month of purchase. Use the monthly total for the household review. Use your Personal ledger if you need to look up the shop or receipt.')],
    ('Why ₹18,400 can appear above a ₹16,600 shared list', 'Suppose the only hidden purchase this month is a ₹1,800 birthday gift. Shared expenses add up to ₹16,600. The household spent ₹18,400. Adding a ₹1,800 adjustment to make the list match would count the gift twice.'),
    'Someone who knows the other purchases could infer the amount from the difference. Hiding an entry in ExpenCircle does not hide a charge on a joint bank statement, a delivery notification or an email receipt.',
    [('Why is the gift missing from a daily view?', 'Daily views show shared details. Private monthly amounts are excluded from partial-month ranges. Compare complete months when checking household totals.'),
     ('Is Individual view access the same setting?', 'No. Individual view access controls whether family members can browse your shared history separately. Hide this transaction applies to a single purchase.')],
    ['family-finance','receipt-attachments','spending-calendar'], 'ynab/comments/dr0fbq/')

from everyday_guides import add_articles
add_articles(problem)

for article in ARTICLES:
    if article.get('screen') == 'payment-reminders':
        article.update(screen='reminder-form', screenshot='03-budgets-and-bills-04', scene=4)

    if article['slug'] == 'keep-receipts-for-warranty-claims':
        article.update(screen='warranty-receipt', frame='receipt.png')
