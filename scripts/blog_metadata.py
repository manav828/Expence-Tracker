"""Shared author roster, key takeaways, verified sources, and SERP metadata for all 62 ExpenCircle guides."""

AUTHORS = {
    'manav': {
        'id': 'manav-satasiya',
        'name': 'Manav Satasiya',
        'initials': 'MS',
        'role': 'Founder & Product Builder, ExpenCircle',
        'bio': 'Designs ExpenCircle’s ledger engine, on-device Android SMS and Gmail parsing, local-first storage, and Cloud sync.',
    },
    'krupali': {
        'id': 'krupali-yadav',
        'name': 'Krupali Yadav',
        'initials': 'KY',
        'role': 'Personal Budgeting & Family Editor, ExpenCircle',
        'bio': 'Writes practical guides on salary allocation, monthly category limits, housing choices, and shared Family ledgers.',
    },
    'devansh': {
        'id': 'devansh-patel',
        'name': 'Devansh Patel',
        'initials': 'DP',
        'role': 'Payments & Cash Flow Contributor, ExpenCircle',
        'bio': 'Covers daily tracking habits, UPI reconciliation, credit card due dates, AutoPay mandates, and statement audits.',
    },
    'asha': {
        'id': 'asha-menon',
        'name': 'Asha Menon',
        'initials': 'AM',
        'role': 'Group Finance & Split Contributor, ExpenCircle',
        'bio': 'Writes worked examples on trip splits, hotel cost sharing, flatmate bills, partial refunds, and work reimbursements.',
    },
}

SOURCES = {
    'sebi_inc_exp': (
        'SEBI Investor Education: Management of Income & Expenses',
        'https://investor.sebi.gov.in/moneymatters-inc-exp.html',
    ),
    'sebi_goals': (
        'SEBI Investor Education: Financial Goals & Budgeting',
        'https://investor.sebi.gov.in/moneymatters-budandfinangoal.html',
    ),
    'ncfe_fepa': (
        'NCFE Adult Financial Education Program (RBI / SEBI / IRDAI / PFRDA)',
        'https://www.ncfe.org.in/fepa/',
    ),
    'cfpb_emergency': (
        'CFPB: Essential Guide to Building an Emergency Fund',
        'https://www.consumerfinance.gov/an-essential-guide-to-building-an-emergency-fund/',
    ),
    'investor_networth': (
        'SEC Investor.gov: Calculate Personal Assets, Liabilities & Net Worth',
        'https://www.investor.gov/introduction-investing/investing-basics/save-and-invest/figure-out-your-finances',
    ),
    'incometax_hra': (
        'Income Tax Department of India: Salaried Deductions, HRA & Form 16',
        'https://www.incometax.gov.in/iec/foportal/help/individual/return-applicable-1',
    ),
    'nch_warranty': (
        'National Consumer Helpline (Department of Consumer Affairs, India)',
        'https://consumerhelpline.gov.in/',
    ),
    'ppac_fuel': (
        'PPAC (Ministry of Petroleum & Natural Gas): Retail Fuel Prices in India',
        'https://ppac.gov.in/retail-selling-price-rsp-of-petrol-diesel-and-domestic-lpg/rsp-of-petrol-and-diesel-in-metro-cities-since-16-6-2017',
    ),
    'gmail_scopes': (
        'Google Workspace Developers: Gmail API OAuth Scopes (gmail.readonly)',
        'https://developers.google.com/workspace/gmail/api/auth/scopes',
    ),
    'google_user_data': (
        'Google API Services User Data Policy & Limited Use Requirements',
        'https://developers.google.com/terms/api-services-user-data-policy',
    ),
    'google_connections': (
        'Google Account Security: Review or Revoke Third-Party App Connections',
        'https://myaccount.google.com/connections',
    ),
    'google_links_help': (
        'Google Account Help: Manage Connections Between Google Account & Apps',
        'https://support.google.com/accounts/answer/13533235?hl=en',
    ),
    'gpay_recurring': (
        'Google Pay India Help: Manage Recurring Payments & UPI Mandates',
        'https://support.google.com/pay/india/answer/10840624?hl=en-IN',
    ),
    'gpay_autopay': (
        'Google Pay India Help: How UPI AutoPay Mandates Work',
        'https://support.google.com/pay/india/answer/10452280?hl=en-IN',
    ),
    'gpay_bills': (
        'Google Pay India Help: Pay Bills & Track Due Dates',
        'https://support.google.com/pay/india/answer/7579062?hl=en-IN',
    ),
    'gplay_subs': (
        'Google Play Help: Cancel, Pause or Review Subscriptions',
        'https://support.google.com/googleplay/answer/7018481?hl=en',
    ),
    'gplay_refunds': (
        'Google Play Help: Refund Policies & Processing Timelines',
        'https://support.google.com/googleplay/answer/2479637?hl=en',
    ),
    'android_perms': (
        'Android Help: Change SMS & Storage App Permissions',
        'https://support.google.com/android/answer/9431959?hl=en',
    ),
    'gmail_filters': (
        'Gmail Help: Create Search Rules & Filters for Bank Alerts',
        'https://support.google.com/mail/answer/6579?hl=en',
    ),
    'gphotos_download': (
        'Google Photos Help: Download Photos & Videos to Your Device',
        'https://support.google.com/photos/answer/7652919?hl=en',
    ),
    'excel_sumifs': (
        'Microsoft Support: SUMIFS Function Syntax & Date Filtering',
        'https://support.microsoft.com/en-us/excel/functions/sumifs-function',
    ),
    'excel_csv': (
        'Microsoft Support: Import or Export CSV Files in Excel',
        'https://support.microsoft.com/en-us/office/import-or-export-text-txt-or-csv-files-5250ac4c-663c-47ce-937b-339e391393ba',
    ),
    'ec_gmail': (
        'ExpenCircle Documentation: Bank Alerts From Gmail & On-Device Sync',
        'https://www.expencircle.com/gmail',
    ),
    'ec_family': (
        'ExpenCircle Documentation: Family Ledger, Permissions & Privacy',
        'https://www.expencircle.com/family',
    ),
    'ec_split': (
        'ExpenCircle Documentation: Split Group Expenses & Settlements',
        'https://www.expencircle.com/split',
    ),
    'ec_privacy': (
        'ExpenCircle Privacy Policy: Storage, Permissions & Data Controls',
        'https://www.expencircle.com/privacy-policy',
    ),
    'ec_privacy_gmail': (
        'ExpenCircle Privacy Policy: Gmail Bank Alerts & Token Handling',
        'https://www.expencircle.com/privacy-policy#gmail-bank-alerts',
    ),
    'ec_privacy_sms': (
        'ExpenCircle Privacy Policy: Android SMS & Phone Permissions',
        'https://www.expencircle.com/privacy-policy#sms-and-phone-permissions',
    ),
    'ec_privacy_storage': (
        'ExpenCircle Privacy Policy: Local Storage vs Cloud Sync',
        'https://www.expencircle.com/privacy-policy#local-storage-and-cloud-sync',
    ),
    'ec_terms_plans': (
        'ExpenCircle Terms of Service: Plans, Renewals & Cancellations',
        'https://www.expencircle.com/terms-of-service#plans-trials-and-pricing',
    ),
}

DEFAULT_PUBLISHED = {
    'hand_dec17': '2026-12-17',
    'hand_dec22': '2026-12-22',
}
MODIFIED_DATE = '2026-12-29'
MODIFIED_LABEL = '29 December 2026'

# Per-slug editorial metadata: author key, 3 concise key takeaways, verified source keys,
# and optional SERP title/meta overrides (without breaking existing collection H1s).
GUIDE_META = {
    '50-30-20-budget-rule-india': {
        'author': 'krupali',
        'published': '2026-12-17',
        'takeaways': [
            'Apply 50% Needs, 30% Wants and 20% Savings to actual post-tax take-home pay, never gross CTC.',
            'Where metro rent or family commitments exceed 50%, shift to 60-20-20 instead of shrinking savings to zero.',
            'Split mixed bills (like work-essential internet plus streaming) once by primary purpose so totals match bank debits.',
        ],
        'sources': ['sebi_goals', 'sebi_inc_exp', 'ncfe_fepa'],
        'seo_title': '50-30-20 Budget Rule for Indian Salaries | ExpenCircle',
    },
    'auto-track-expenses-gmail-sms-india': {
        'author': 'manav',
        'published': '2026-12-17',
        'takeaways': [
            'Android bank SMS detection and on-device Gmail bank alerts are optional; raw emails and tokens never upload to ExpenCircle servers.',
            'Gmail checks scan up to 50 matching messages from the last 7 days when opening or resuming the app.',
            'Reconcile alerts against completed bank debits before saving to avoid double-counting identical SMS and email receipts.',
        ],
        'sources': ['gmail_scopes', 'google_user_data', 'ec_privacy_gmail'],
        'seo_title': 'SMS & Gmail Expense Tracking Privacy Guide (India) | ExpenCircle',
        'seo_desc': 'See how Android SMS logging and on-device Gmail bank alerts work in India, what stays on your phone, and how to stop duplicate debits.',
    },
    'credit-card-billing-cycle-and-due-date-india': {
        'author': 'devansh',
        'published': '2026-12-29',
        'takeaways': [
            'Your billing cycle ends on the statement date; pay Total Amount Due by the due date to preserve the full interest-free grace period.',
            'Paying only the 5% Minimum Due leaves unpaid principal compounding at high APR and typically removes interest-free grace on new swipes.',
            'Log individual card purchases when bought and exclude monthly card bill repayments so spending reports never double-count.',
        ],
        'sources': ['ncfe_fepa', 'sebi_inc_exp', 'gpay_bills'],
    },
    'save-money-50k-to-1l-salary-india': {
        'author': 'krupali',
        'published': '2026-12-29',
        'takeaways': [
            'Move 20–30% into savings and sinking reserves on payday rather than waiting to see what remains at month-end.',
            'Adjust flexible dining and shopping caps when city rent or monthly parent support pushes fixed essentials past 50%.',
            'Split every future salary increment automatically—banking at least half before upgrading lifestyle commitments.',
        ],
        'sources': ['sebi_inc_exp', 'sebi_goals', 'ncfe_fepa'],
    },
    'track-upi-lite-and-small-payments-india': {
        'author': 'devansh',
        'published': '2026-12-29',
        'takeaways': [
            'Banks notify only when you top up UPI Lite from savings—never count both wallet loads and individual small scans.',
            'Pick one system cleanly: count the ₹1,000–₹2,000 load once as a micro-spend envelope, OR mark loads Self-Transfer and batch real items nightly.',
            'Reconcile small chai and metro scans every Sunday evening with Add Another Entry so month-end balances always match.',
        ],
        'sources': ['gpay_bills', 'ec_privacy_sms', 'sebi_inc_exp'],
    },
    'best-expense-tracker-app-india': {
        'author': 'manav',
        'published': '2026-12-17',
        'takeaways': [
            'Test any expense tracker with the same 7 checks: salary separation, small UPI entry, card repayments, variable bills, splits and export.',
            'Ensure ATM withdrawals and credit card bill payments never inflate real purchase totals (e.g. ₹1,100 spent must stay ₹1,100).',
            'Review privacy terms and storage options before granting SMS or Gmail permissions or relying on cloud backups.',
        ],
        'sources': ['google_user_data', 'ncfe_fepa', 'ec_privacy'],
    },
    'budget-with-irregular-income': {
        'author': 'krupali',
        'published': '2026-12-22',
        'takeaways': [
            'Budget only cash already sitting in your bank account today, never pending client invoices.',
            'Compare cumulative essentials due before the next conservative payment date to spot a timing shortfall early.',
            'Test a late-payment scenario before making discretionary commitments during strong billing months.',
        ],
        'sources': ['cfpb_emergency', 'sebi_goals', 'ncfe_fepa'],
        'seo_title': 'Budget With Irregular Freelance Income (India) | ExpenCircle',
    },
    'calculate-personal-net-worth-india': {
        'author': 'krupali',
        'published': '2026-12-22',
        'takeaways': [
            'Net worth is a point-in-time snapshot: current value of assets owned minus outstanding principal debts on the same date.',
            'For home or vehicle loans, list only the outstanding loan principal—not future EMIs that bundle future interest.',
            'Do not confuse illiquid property equity with liquid emergency cash available for bills today.',
        ],
        'sources': ['investor_networth', 'sebi_inc_exp', 'ncfe_fepa'],
        'seo_title': 'Personal Net Worth Calculator & Guide (India) | ExpenCircle',
        'seo_desc': 'Calculate personal net worth in India with our free calculator. List dated assets and debts cleanly without double-counting home loans.',
    },
    'check-autopay-google-pay-india': {
        'author': 'devansh',
        'published': '2026-12-22',
        'takeaways': [
            'Open Profile → Autopay in Google Pay India to inspect Live, Pending and Completed mandates.',
            'A maximum mandate cap is an upper limit, not the actual monthly charge; verify each merchant statement.',
            'Loan EMIs on AutoPay must be cancelled directly with the lender, and bank debits checked before your next payday.',
        ],
        'sources': ['gpay_recurring', 'gpay_autopay', 'gplay_subs'],
        'seo_title': 'Check Google Pay UPI AutoPay + Reserve Calculator | ExpenCircle',
        'seo_desc': 'Find Live, Pending and Completed UPI AutoPay mandates in Google Pay and calculate what is due before payday with our free reserve tool.',
    },
    'excel-monthly-expenses-sumifs': {
        'author': 'manav',
        'published': '2026-12-22',
        'takeaways': [
            'Use a three-criteria SUMIFS formula matching category plus >= month start and < next month start.',
            'Using strictly less-than the 1st of next month cleanly captures late-evening transactions with timestamps on the 30th or 31st.',
            'Verify exported dates parse consistently before summing across regional DD/MM vs MM/DD Excel settings.',
        ],
        'sources': ['excel_sumifs', 'excel_csv', 'ec_privacy'],
    },
    'how-much-rent-can-i-afford': {
        'author': 'krupali',
        'published': '2026-12-22',
        'takeaways': [
            'Calculate your rent ceiling from take-home pay minus non-housing essentials, EMIs, family support and planned savings.',
            'Subtract apartment maintenance, utilities and daily commute costs so a cheaper far-off flat is compared fairly.',
            'Set aside upfront security deposit and brokerage separately instead of counting old deposit refunds as cash in hand.',
        ],
        'sources': ['incometax_hra', 'sebi_goals', 'ncfe_fepa'],
        'seo_title': 'How Much Rent Can I Afford? Free Calculator | ExpenCircle',
        'seo_desc': 'Calculate a realistic monthly rent ceiling on your Indian take-home salary with our free rent affordability calculator.',
    },
    'how-to-build-emergency-fund-and-sinking-funds': {
        'author': 'krupali',
        'published': '2026-12-17',
        'takeaways': [
            'Keep emergency funds for unexpected income shocks or medical gaps, and sinking funds for known yearly renewals like insurance.',
            'Divide each annual bill by the months remaining until its due date when starting partway through the cycle.',
            'Track transfers into reserves separately from expenses so monthly spending trends remain accurate.',
        ],
        'sources': ['cfpb_emergency', 'sebi_goals', 'ncfe_fepa'],
    },
    'how-to-manage-household-expenses-family': {
        'author': 'krupali',
        'published': '2026-12-17',
        'takeaways': [
            'Agree up front which shared bills belong in the household total and who logs each item so nothing is entered twice.',
            'Track internal bank transfers between partners separately from actual purchases.',
            'Review shared totals on one cadence while respecting individual privacy preferences on personal items.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_family'],
    },
    'how-to-save-money-from-salary-every-month': {
        'author': 'krupali',
        'published': '2026-12-17',
        'takeaways': [
            'Pay savings first: subtract fixed commitments, upcoming bills and annual reserves right when salary credits.',
            'Compare actual post-payday withdrawals against targets before raising limits or assuming an expense trend.',
            'Recalculate your flexible pool immediately during lower-income months or delayed work reimbursements.',
        ],
        'sources': ['sebi_inc_exp', 'sebi_goals', 'ncfe_fepa'],
        'seo_title': 'Save Money From Salary Every Month: 5-Step Plan | ExpenCircle',
        'seo_desc': 'Step-by-step salary saving plan for India: allocate commitments first on payday, isolate leaks, reserve annual bills and keep savings untouched.',
    },
    'how-to-split-group-expenses-flatmates-and-trips': {
        'author': 'asha',
        'published': '2026-12-17',
        'takeaways': [
            'Assign each shared expense only to the people who joined so non-participants never subsidize skipped meals or cabs.',
            'Pick Equal, Unequal or Percentage shares cleanly and confirm shares equal the receipt total.',
            'Use debt simplification at trip end to settle net balances in the fewest transfers without changing anyone’s true share.',
        ],
        'sources': ['ec_split', 'gpay_bills', 'sebi_inc_exp'],
    },
    'how-to-stop-overspending-on-upi-and-food-delivery': {
        'author': 'devansh',
        'published': '2026-12-17',
        'takeaways': [
            'Evaluate food delivery by final checkout rupees paid—including fees and add-ons bought just for free delivery.',
            'Separate raw groceries from delivered takeout even when ordered through the same quick-commerce app.',
            'Compare identical 7-day windows before measuring whether a routine tweak actually cut weekly cash outflow.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_privacy'],
    },
    'how-to-track-daily-expenses-india': {
        'author': 'devansh',
        'published': '2026-12-17',
        'takeaways': [
            'Pair a consistent evening check with payment history rather than attempting to reconstruct forgotten weeks later.',
            'Keep Groceries separate from Restaurant & Food Delivery and exclude self-transfers from spending categories.',
            'Start with 7 core categories and split only when the extra detail would actually change a spending decision.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_gmail'],
    },
    'indian-wedding-budget-calculator': {
        'author': 'krupali',
        'published': '2026-12-22',
        'takeaways': [
            'Total wedding function budget equals fixed vendor quotes + (billable plates × all-in plate rate) + contingency reserve.',
            'Remember contracted minimum plate guarantees still apply even if fewer guests attend than expected.',
            'Track advance payments only to find remaining cash due—never subtract advances from the total contract price.',
        ],
        'sources': ['sebi_goals', 'nch_warranty', 'ncfe_fepa'],
        'seo_title': 'Indian Wedding Budget Calculator & Vendor List | ExpenCircle',
        'seo_desc': 'Free Indian wedding budget calculator: estimate catering plates, fixed vendor quotes, advances and guest capacity before booking.',
    },
    'local-first-vs-cloud-expense-tracker-privacy': {
        'author': 'manav',
        'published': '2026-12-17',
        'takeaways': [
            'Personal entries in ExpenCircle start local on your device/browser; cloud backup is an explicit opt-in with flexible schedules.',
            'Offline-only ledgers stay private on one phone until synced, while Family and Split features require cloud storage.',
            'Back up via scheduled cloud sync or CSV/JSON exports before switching phones or clearing browser site data.',
        ],
        'sources': ['ec_privacy_storage', 'ec_privacy', 'google_user_data'],
    },
    'manage-30000-salary-india': {
        'author': 'krupali',
        'published': '2026-12-22',
        'takeaways': [
            'Deduct rent, family support, EMIs and savings reserve first; manage only the remaining pool as a daily/weekly limit.',
            'Divide remaining cash over actual paydays (e.g. 30 or 35 days) rather than four equal weeks to avoid running out on day 28.',
            'Use the embedded calculator whenever fixed commitments or pay cycle days shift mid-month.',
        ],
        'sources': ['sebi_inc_exp', 'sebi_goals', 'ncfe_fepa'],
        'seo_title': '₹30,000 Salary Budget Plan & Free Calculator | ExpenCircle',
        'seo_desc': 'Manage a ₹30,000 salary in India with our free daily allowance calculator. Plan around rent, family support and 5-week pay cycles.',
    },
    'monthly-15-minute-money-reset-checklist': {
        'author': 'krupali',
        'published': '2026-12-17',
        'takeaways': [
            'Run a focused 15-minute close: 3 min missing rows, 4 min category variance, 3 min split settlements, 3 min upcoming bills, 2 min export.',
            'Verify Split balances and unresolved work reimbursements before resetting targets for next salary cycle.',
            'Archive a clean CSV or JSON copy monthly to avoid losing history during device changes.',
        ],
        'sources': ['sebi_inc_exp', 'excel_csv', 'ec_privacy_storage'],
    },
    'petrol-cost-per-km-calculator': {
        'author': 'devansh',
        'published': '2026-12-22',
        'takeaways': [
            'Actual petrol cost per km equals pump price per litre divided by measured tank-to-tank mileage.',
            'Measure full-tank refills across actual daily traffic rather than relying only on manufacturer brochure mileage.',
            'Include parking and tolls alongside fuel when comparing two commute routes or public transit.',
        ],
        'sources': ['ppac_fuel', 'sebi_inc_exp', 'ec_privacy'],
        'seo_title': 'Petrol Cost per Km Calculator for Car & Bike | ExpenCircle',
        'seo_desc': 'Free petrol cost per km calculator for Indian cars and bikes. Calculate mileage from real fill-ups and compare monthly commute costs.',
    },
    'pg-vs-flat-bangalore': {
        'author': 'krupali',
        'published': '2026-12-22',
        'takeaways': [
            'Compare PG vs shared flat on recurring monthly rent, utilities, food and commute plus amortized non-refundable setup costs.',
            'Keep refundable security deposits out of monthly expense cost, though budget the upfront liquidity required before moving.',
            'Test realistic lease durations (e.g. 6 vs 18 months) because setup and brokerage shrink on longer stays.',
        ],
        'sources': ['incometax_hra', 'sebi_goals', 'ncfe_fepa'],
        'seo_title': 'PG vs Flat in Bengaluru: Free Cost Calculator | ExpenCircle',
        'seo_desc': 'Compare PG vs shared flat costs in Bengaluru with our free calculator covering rent, food, commute, setup costs and security deposits.',
    },
    'save-one-lakh-in-one-year': {
        'author': 'krupali',
        'published': '2026-12-22',
        'takeaways': [
            'Saving ₹1,00,000 from zero over 12 months requires ~₹8,334/month before accounting for any starting balance.',
            'Recalculate immediately across remaining paydays after any missed month instead of doubling pressure silently.',
            'Keep the goal calculator conservative—exclude uncertain returns until interest actually posts.',
        ],
        'sources': ['sebi_goals', 'cfpb_emergency', 'ncfe_fepa'],
        'seo_title': 'Save ₹1 Lakh in 1 Year: Free Monthly Calculator | ExpenCircle',
        'seo_desc': 'Free ₹1 lakh savings goal calculator: enter your starting balance and remaining paydays to see your exact monthly target.',
    },
    'total-spent-on-zomato': {
        'author': 'devansh',
        'published': '2026-12-22',
        'takeaways': [
            'Calculate true personal food spend as total order payments minus confirmed refunds and friend repayments.',
            'Include packaging, platform fees and delivery charges once per order rather than menu subtotal alone.',
            'Compare complete date windows across order emails or statement exports to catch missed or shared orders.',
        ],
        'sources': ['gmail_filters', 'nch_warranty', 'sebi_inc_exp'],
        'seo_title': 'Check Total Zomato Spend + Food Cost Calculator | ExpenCircle',
        'seo_desc': 'Calculate your real monthly or yearly Zomato spend after discounts, refunds and friend splits with our free food-spending calculator.',
    },
    'track-expenses-from-bank-statement': {
        'author': 'devansh',
        'published': '2026-12-22',
        'takeaways': [
            'Verify Opening Balance + Credits − Debits equals Closing Balance before categorizing any individual statement line.',
            'Tag self-transfers, ATM withdrawals and credit card bill repayments separately so spending never double-counts.',
            'Assign each debit to its purchase category using merchant descriptions and transaction timestamps.',
        ],
        'sources': ['sebi_inc_exp', 'excel_csv', 'ncfe_fepa'],
        'seo_title': 'Track Bank Statement Expenses + Free Calculator | ExpenCircle',
        'seo_desc': 'Turn Indian bank statement PDFs or CSV rows into accurate monthly spending without double-counting self-transfers. Free balance checker inside.',
    },
    'track-partial-refunds': {
        'author': 'asha',
        'published': '2026-12-22',
        'takeaways': [
            'Treat refunds as reducing the net cost of the original purchase rather than counting returned cash as earned income.',
            'Keep the original purchase date for cash-flow logs and tie multi-part credits to one shared order tag.',
            'Record store-credit vouchers separately so actual bank balances never diverge from merchant wallet credits.',
        ],
        'sources': ['nch_warranty', 'gplay_refunds', 'sebi_inc_exp'],
    },
    'track-upi-cash-and-credit-card-spending-together': {
        'author': 'devansh',
        'published': '2026-12-17',
        'takeaways': [
            'For purchase tracking, record expenses when buying items—not when withdrawing ATM cash or paying card bills.',
            'Match mixed UPI, cash and card entries against bank debits once per pay period to keep net totals clean.',
            'Separate card fees/interest from principal repayments so actual finance charges remain visible.',
        ],
        'sources': ['sebi_inc_exp', 'gpay_bills', 'ncfe_fepa'],
    },
    'track-work-expense-reimbursements': {
        'author': 'asha',
        'published': '2026-12-22',
        'takeaways': [
            'Track Paid, Submitted, Approved and Received in separate columns so partial or delayed claims remain clear.',
            'Tie combined company payouts back to specific receipt claims using a consistent claim or trip tag.',
            'Keep work-reimbursed travel separate from personal budgets so company advances do not distort personal spend.',
        ],
        'sources': ['nch_warranty', 'excel_csv', 'sebi_inc_exp'],
    },
    # ─── 36 GENERATED GUIDES ───────────────────────────────────────────────────
    'daily-expenses': {
        'author': 'manav',
        'takeaways': [
            'ExpenCircle separates Expenses from Income (Credit) so salary credits never inflate monthly spending.',
            'The guided add form advances automatically from category to payment method to amount.',
            'Always label self-transfers out of purchase totals so wallet reloads are not counted twice.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_privacy'],
    },
    'multiple-entries': {
        'author': 'manav',
        'takeaways': [
            'Use Add Another Entry to log several cash or UPI purchases together in a single batch review.',
            'Each row supports its own category, payment method, date and note while saving as separate ledger records.',
            'Check the combined top batch total against daily receipts before saving to catch duplicates early.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_privacy'],
    },
    'sms-logging': {
        'author': 'manav',
        'takeaways': [
            'On Android, optional SMS detection suggests debit/credit entries locally on your phone after bank alerts arrive.',
            'Review the detected amount, payment method and ledger before saving to avoid duplicating manual entries.',
            'You can turn off Android SMS access anytime in system permissions and continue manual entry.',
        ],
        'sources': ['android_perms', 'ec_privacy_sms', 'ec_gmail'],
    },
    'receipt-attachments': {
        'author': 'manav',
        'takeaways': [
            'Attach an invoice photo or PDF inside Bill & Receipt so warranty proof lives directly alongside the expense.',
            'Add product model and seller name in notes so receipts stay searchable months later.',
            'Keep originals separately if needed, as receipt attachments do not parse line items automatically.',
        ],
        'sources': ['nch_warranty', 'ec_privacy', 'ec_privacy_storage'],
    },
    'spending-analytics': {
        'author': 'manav',
        'takeaways': [
            'Switch between Ledger and Expense Breakdown over identical date periods to compare category totals fairly.',
            'Income entries remain completely excluded from spending charts and percentage slices.',
            'Compare actual rupee totals first—a smaller total spend automatically makes unchanged categories look larger by percentage.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_privacy'],
    },
    'spending-calendar': {
        'author': 'manav',
        'takeaways': [
            'Use Calendar view in Analytics to inspect daily spend totals and spot single-day anomalies like annual renewals.',
            'Assign each transaction its real purchase date so late-entered receipts map to the right day.',
            'Verify blank calendar days against payment app history before treating them as no-spend days.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_privacy'],
    },
    'monthly-budget': {
        'author': 'krupali',
        'takeaways': [
            'Category budgets track monthly recorded expenses in real time and surface warning alerts at 80% usage.',
            'Budgets provide visibility without blocking payments; adjust per-trip allowances mid-month from remaining room.',
            'Exclude income and internal transfers so monthly progress reflects true consumption only.',
        ],
        'sources': ['sebi_goals', 'sebi_inc_exp', 'ec_terms_plans'],
    },
    'payment-reminders': {
        'author': 'devansh',
        'takeaways': [
            'Create bill reminders even when variable statement amounts are unknown—leave the amount blank until billing.',
            'Confirm real bank or UPI payment before tapping Mark Paid, which logs an expense entry.',
            'Separate Upcoming, Completed and Paused tabs keep recurring rent, card bills and annual renewals organized.',
        ],
        'sources': ['gpay_bills', 'gpay_recurring', 'ec_terms_plans'],
    },
    'notifications': {
        'author': 'manav',
        'takeaways': [
            'The Notifications centre aggregates due bill reminders, >=80% budget warnings and update alerts in one view.',
            'Act on alerts from the payment source first; marking a reminder paid records the ledger entry locally/synced.',
            'Dismissing a notification clears the banner without cancelling underlying bank mandates.',
        ],
        'sources': ['gpay_bills', 'gplay_subs', 'ec_terms_plans'],
    },
    'trip-splits': {
        'author': 'asha',
        'takeaways': [
            'Pick Paid by and Split with independently for every bill so only real participants share each charge.',
            'Use Equal, Unequal or Percentage splits and verify the total matches the final receipt.',
            'A group member can pay for a group ride or meal without taking an ownership share themselves.',
        ],
        'sources': ['ec_split', 'gpay_bills', 'sebi_inc_exp'],
    },
    'placeholder-members': {
        'author': 'asha',
        'takeaways': [
            'Start adding shared bills immediately with named placeholder friends before everyone installs the app.',
            'Give duplicate first names distinct initials so no one links the wrong friend later.',
            'Link each joined account directly to their existing placeholder instead of creating a second profile.',
        ],
        'sources': ['ec_split', 'ec_privacy', 'google_links_help'],
    },
    'participant-groups': {
        'author': 'asha',
        'takeaways': [
            'Bundle frequent subsets like couples or families into participant groups for faster multi-person splits.',
            'Choosing a participant group selects its members while letting you override individuals per receipt.',
            'Decide before the trip whether bills split per person or equally per household unit.',
        ],
        'sources': ['ec_split', 'ec_family', 'sebi_inc_exp'],
    },
    'group-settlements': {
        'author': 'asha',
        'takeaways': [
            'Settle computes net group balances across all expenses and recorded repayments continuously.',
            'Debt simplification reduces the number of bank/UPI transfers while preserving everyone’s exact net total.',
            'Transfer funds externally first, then record the settlement inside the group so history stays accurate.',
        ],
        'sources': ['ec_split', 'gpay_bills', 'ncfe_fepa'],
    },
    'trip-mode': {
        'author': 'asha',
        'takeaways': [
            'Keep an active Split group pinned with Trip Mode during travel so shared bills stay one tap away.',
            'Review participants at every stop to keep personal snacks separate from shared fuel or hotels.',
            'Switch Trip Mode off or select a new group when returning home so daily entries stay organized.',
        ],
        'sources': ['ec_split', 'sebi_inc_exp', 'ec_privacy'],
    },
    'group-photos': {
        'author': 'asha',
        'takeaways': [
            'Upload trip pictures into the group Photos vault so everyone receives originals without chat compression.',
            'Each photo upload remains available for a 48-hour sharing window before automatic expiry.',
            'Confirm everyone downloads favorites locally; never keep high-value documents or sole originals here.',
        ],
        'sources': ['gphotos_download', 'ec_split', 'ec_privacy'],
    },
    'photo-boosts': {
        'author': 'asha',
        'takeaways': [
            'Group photo capacity follows the group creator’s plan unless an eligible member activates a temporary Photo Boost.',
            'Photo Boosts add extra storage capacity (such as +5 GB for 48 hours) without extending any file’s 48-hour expiry.',
            'Family plan boosts belong individually to each paid member rather than drawing from a pooled quota.',
        ],
        'sources': ['gphotos_download', 'ec_terms_plans', 'ec_split'],
    },
    'cloud-backup': {
        'author': 'manav',
        'takeaways': [
            'Personal expense ledgers start local-only on your device/browser unless you opt in to Cloud Backup.',
            'Choose between Every change, Weekly, Every two weeks or Monthly sync schedules—plus Back up now anytime.',
            'Always trigger and verify a cloud backup or CSV export before formatting or switching devices.',
        ],
        'sources': ['ec_privacy_storage', 'ec_privacy', 'google_user_data'],
    },
    'data-export': {
        'author': 'manav',
        'takeaways': [
            'Export your personal ledger as CSV for Excel/Google Sheets or JSON for structured archive backups.',
            'Verify row count, first/last date and monthly expense total before archiving or editing.',
            'Ledger exports keep raw data portable offline without automatically syncing live into external sheets.',
        ],
        'sources': ['excel_csv', 'ec_privacy_storage', 'ec_privacy'],
    },
    'membership-plans': {
        'author': 'manav',
        'takeaways': [
            'Free covers daily tracking, SMS suggestions on Android and group splits; Plus/Family add calendar, unlimited bills & photo boosts.',
            'On Family plans, every approved member gets individual Plus-level benefits plus a private personal ledger.',
            'Compare real feature usage and verify current renewal pricing in-app before subscribing.',
        ],
        'sources': ['ec_terms_plans', 'ec_family', 'gplay_subs'],
    },
    'family-finance': {
        'author': 'krupali',
        'takeaways': [
            'Toggle between Personal and Family on Home to view either personal transactions or consolidated household spend.',
            'Each personal entry is saved once—never re-entered into a second table—and private gifts still count in monthly totals.',
            'Partner-to-partner internal transfers can be excluded from household spending to prevent double counting.',
        ],
        'sources': ['ec_family', 'sebi_inc_exp', 'ec_privacy'],
    },
    'track-small-upi-payments-without-sms': {
        'author': 'devansh',
        'takeaways': [
            'Many Indian banks suppress SMS below small thresholds; sweep your UPI app payment history once each evening.',
            'Enter missed chai, auto and snack spends together with Add Another Entry without leaving gaps.',
            'Check amount + timestamp + UPI reference when identical small payments happen on the same day.',
        ],
        'sources': ['gpay_bills', 'ec_gmail', 'ec_privacy_sms'],
    },
    'where-did-my-upi-money-go': {
        'author': 'devansh',
        'takeaways': [
            'Separate true UPI purchases from self-transfers and credit card repayments before reading monthly spend.',
            'Compare identical day counts (e.g. Days 1–12 vs last month Days 1–12) in Analytics instead of partial vs full months.',
            'Inspect rupee totals per category in Expense Breakdown rather than percentage slices alone.',
        ],
        'sources': ['sebi_inc_exp', 'gpay_bills', 'ncfe_fepa'],
        'seo_title': 'Where Did My UPI Money Go? Track Monthly Spend | ExpenCircle',
        'seo_desc': 'Track where your UPI money goes each month. Filter self-transfers and card repayments, compare categories fairly and spot delivery leaks.',
    },
    'split-trip-costs-couples-kids-solo-travellers': {
        'author': 'asha',
        'takeaways': [
            'Track each traveller individually (including children as placeholders) before grouping couples for settlement.',
            'Assign unequal weights or exclude non-participants cleanly when only part of a group shares rides or tickets.',
            'Combine household members via Participant Groups only for quicker entry while keeping exact arithmetic intact.',
        ],
        'sources': ['ec_split', 'sebi_inc_exp', 'ncfe_fepa'],
    },
    'hide-gift-in-shared-family-budget': {
        'author': 'krupali',
        'takeaways': [
            'Toggle Hide this transaction under Receipt & privacy before saving so gift details stay visible only to you.',
            'Hidden expenses remain included in full-month household spending totals without exposing merchant names.',
            'Watch bank SMS/emails separately if partners share an account or alert mailbox.',
        ],
        'sources': ['ec_family', 'ec_privacy', 'sebi_inc_exp'],
    },
    'remember-multiple-credit-card-due-dates': {
        'author': 'devansh',
        'takeaways': [
            'Set individual Monthly reminders using each card’s payment due date—leaving variable statement amounts blank until ready.',
            'Use distinct nicknames instead of sensitive card numbers, PINs or CVVs in reminder titles.',
            'Switch cards with shifting due dates to One-Time reminders synced from each monthly statement.',
        ],
        'sources': ['gpay_bills', 'ncfe_fepa', 'sebi_inc_exp'],
    },
    'remember-annual-subscription-renewals': {
        'author': 'devansh',
        'takeaways': [
            'Schedule yearly renewal reminders 3–7 days BEFORE cancellation cutoffs, putting the charge date in notes.',
            'Track free trials with One-Time reminders set ahead of auto-conversion deadlines across time zones.',
            'Cancel directly with Google Play, App Store or the merchant and remove obsolete reminders once confirmed.',
        ],
        'sources': ['gplay_subs', 'gpay_recurring', 'ec_terms_plans'],
    },
    'track-atm-withdrawals-and-cash-spending': {
        'author': 'devansh',
        'takeaways': [
            'Treat ATM cash withdrawals as wallet transfers—count individual cash purchases when spent, not when withdrawn.',
            'Log separate bank ATM fees once on their own expense row while excluding the cash principal itself.',
            'Reconcile physical notes remaining in your wallet each evening against opening cash + withdrawals − cash entries.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_privacy'],
    },
    'avoid-double-counting-credit-card-payments': {
        'author': 'devansh',
        'takeaways': [
            'Record individual card purchases in expense categories; avoid logging the monthly bill repayment as a second purchase.',
            'Span date filters across both statement and payment months when hunting sudden spending spikes.',
            'Record genuine interest charges or late fees once while skipping card principal settlement debits.',
        ],
        'sources': ['sebi_inc_exp', 'gpay_bills', 'ncfe_fepa'],
    },
    'split-one-receipt-across-budget-categories': {
        'author': 'krupali',
        'takeaways': [
            'Split mixed supermarket receipts across categories using Add Another Entry so groceries never absorb cleaning supplies.',
            'Allocate basket-wide coupons proportionally so the batch sum matches your final debit.',
            'Attach the full invoice once and reference it across the sibling rows with a shared note.',
        ],
        'sources': ['nch_warranty', 'sebi_inc_exp', 'sebi_goals'],
    },
    'stretch-grocery-budget-until-month-end': {
        'author': 'krupali',
        'takeaways': [
            'Take remaining monthly grocery budget, reserve known upcoming staples (like bulk rice/oil) and divide by expected trips.',
            'Check five-week months separately so Saturday grocery allowances stretch evenly without month-end shortfalls.',
            'Recheck miscategorized cleaning/household items before raising monthly food limits.',
        ],
        'sources': ['sebi_goals', 'sebi_inc_exp', 'ncfe_fepa'],
    },
    'find-no-spend-days-in-calendar': {
        'author': 'devansh',
        'takeaways': [
            'Treat blank dates in Calendar as candidates until verified against UPI history, cash fares and next-day entries.',
            'Define upfront whether recurring utility autopays break a discretionary no-spend challenge.',
            'Compare total rupees spent over the month alongside blank-day streaks so pre-buying does not mask real cost.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_privacy'],
    },
    'restart-expense-tracking-after-missing-days': {
        'author': 'devansh',
        'takeaways': [
            'Resume from today’s verified purchases using batch entry rather than abandoning tracking over an incomplete past week.',
            'Mark the earliest clean restart date in your notes so Analytics comparisons only measure complete date runs.',
            'Never invent guessed lump sums for missed days—leave unknown gaps excluded until confirmed.',
        ],
        'sources': ['sebi_inc_exp', 'ncfe_fepa', 'ec_privacy'],
    },
    'keep-receipts-for-warranty-claims': {
        'author': 'asha',
        'takeaways': [
            'Store item model, shop name and serial/order ref in the note alongside an invoice image inside ExpenCircle.',
            'Check seller order emails/apps or send your UPI date, branch and amount to request a duplicate GST invoice.',
            'If valid warranty service is denied despite proof of purchase, consumers can escalate on India’s National Consumer Helpline.',
        ],
        'sources': ['nch_warranty', 'gmail_filters', 'ec_privacy'],
        'seo_title': 'Find Lost Receipts & Store Warranty Bills | ExpenCircle',
        'seo_desc': 'Lost a warranty bill? Recover duplicate invoices from sellers or emails, know consumer rights, and save readable receipts inside ExpenCircle.',
    },
    'export-expenses-to-excel-without-duplicates': {
        'author': 'manav',
        'takeaways': [
            'Keep a dated raw CSV backup and either replace the whole raw tab or append strictly after your last imported date.',
            'Never delete identical-rupee rows by amount alone—check time and merchant before assuming duplicates.',
            'Use CSV for Excel / Google Sheets workflows and JSON when archiving structured app records.',
        ],
        'sources': ['excel_csv', 'excel_sumifs', 'ec_privacy_storage'],
    },
    'split-hotel-bill-different-nights': {
        'author': 'asha',
        'takeaways': [
            'Choose between nightly rates (split each night’s actual price among its guests) or flat person-night averaging before booking.',
            'Paid by tracks who settled the hotel desk; Split with controls who actually shares each night.',
            'Divide shared cleaning or extra-bed charges once rather than duplicating inside both room and total entries.',
        ],
        'sources': ['ec_split', 'sebi_inc_exp', 'nch_warranty'],
    },
    'collect-trip-photos-without-losing-them-in-chat': {
        'author': 'asha',
        'takeaways': [
            'Use your trip’s ExpenCircle Photos tab to share full-resolution picks instead of compressed chat threads.',
            'Download keepers before each batch’s 48-hour expiry window closes and confirm originals opened cleanly.',
            'Never upload tickets, ID cards or sole backups—treat group Photo Vault strictly as a temporary handoff.',
        ],
        'sources': ['gphotos_download', 'ec_split', 'ec_privacy'],
        'seo_title': 'Collect Group Trip Photos Before Access Expires | ExpenCircle',
    },
}


def validate_registry(expected_slugs):
    missing = set(expected_slugs) - set(GUIDE_META)
    extra = set(GUIDE_META) - set(expected_slugs)
    assert not missing and not extra, f'Registry mismatch: missing={missing}, extra={extra}'
    for slug, info in GUIDE_META.items():
        assert info['author'] in AUTHORS, slug
        assert len(info['takeaways']) == 3, slug
        assert 1 <= len(info['sources']) <= 4, slug
        for s_key in info['sources']:
            assert s_key in SOURCES, (slug, s_key)


def get_author(slug):
    return AUTHORS[GUIDE_META[slug]['author']]


def get_author_jsonld(slug):
    a = get_author(slug)
    return {
        '@type': 'Person',
        'name': a['name'],
        'jobTitle': a['role'],
        'url': 'https://www.expencircle.com/discover/guides#authors',
    }


def render_meta_byline(slug, updated_iso=MODIFIED_DATE, updated_label=MODIFIED_LABEL, extra_meta=''):
    a = get_author(slug)
    from html import escape as e
    parts = [
        f'<span>By {e(a["name"])} · {e(a["role"])}</span>',
        f'<span>Updated <time datetime="{updated_iso}">{updated_label}</time></span>',
    ]
    if extra_meta:
        parts.append(f'<span>{extra_meta}</span>')
    return ''.join(parts)


def render_key_takeaways(slug):
    from html import escape as e
    bullets = ''.join(f'<li>{e(item)}</li>' for item in GUIDE_META[slug]['takeaways'])
    return (
        '<section class="key-takeaways" aria-label="Key takeaways">'
        '<p class="eyebrow"><span></span>Key takeaways</p>'
        '<h2>In brief</h2>'
        f'<ul>{bullets}</ul>'
        '</section>'
    )


def render_sources(slug):
    from html import escape as e
    items = []
    for s_key in GUIDE_META[slug]['sources']:
        label, url = SOURCES[s_key]
        if url.startswith('https://www.expencircle.com/'):
            rel_url = url.replace('https://www.expencircle.com', '')
            items.append(f'<li><a href="{e(rel_url, quote=True)}">{e(label)}</a></li>')
        else:
            items.append(
                f'<li><a href="{e(url, quote=True)}" target="_blank" rel="noopener noreferrer">{e(label)}</a></li>'
            )
    return (
        '<section class="guide-sources" aria-label="Sources and references">'
        '<h2>Sources &amp; official references</h2>'
        f'<ul>{"".join(items)}</ul>'
        '</section>'
    )


def render_author_card(slug):
    from html import escape as e
    a = get_author(slug)
    return (
        '<aside class="author-trust" aria-label="About the author">'
        '<div class="author-head">'
        f'<span class="author-avatar" aria-hidden="true">{e(a["initials"])}</span>'
        f'<div><strong>{e(a["name"])}</strong><span class="author-role">{e(a["role"])}</span></div>'
        '</div>'
        f'<p>{e(a["bio"])}</p>'
        '</aside>'
    )


def resolve_seo_meta(slug, default_title, default_desc):
    info = GUIDE_META[slug]
    title = info.get('seo_title', default_title)
    desc = info.get('seo_desc', default_desc)
    return title, desc


ILLUSTRATIONS = {
    '50-30-20-budget-rule-india': ('/discover/guide-images/illus-salary-plan.webp', 'Editorial illustration showing a payday calendar beside three clean allocation trays for essentials, wants, and savings growth', 'Divide take-home salary cleanly on payday before monthly discretionary spending blurs the categories.'),
    'auto-track-expenses-gmail-sms-india': ('/discover/guide-images/illus-bills-statements.webp', 'Editorial illustration showing layered bank alert sheets with verification checkmarks and a magnifying glass', 'Automated bank SMS and Gmail alerts stay on-device while you review matches against your ledger.'),
    'best-expense-tracker-app-india': ('/discover/guide-images/illus-expense-tools.webp', 'Editorial illustration comparing a structured budget sheet with a checklist app and group expense tracker', 'Compare candidate apps with real payment workflows rather than marketing checklists.'),
    'budget-with-irregular-income': ('/discover/guide-images/illus-emergency-sinking.webp', 'Editorial illustration of a balance scale, safety umbrella arch, and stepping-stone savings blocks', 'Plan irregular freelance cash flow strictly from cleared cash in the bank today.'),
    'calculate-personal-net-worth-india': ('/discover/guide-images/illus-emergency-sinking.webp', 'Editorial illustration of balanced asset weights and protected long-term savings reserves', 'A net worth snapshot weighs current asset values against remaining loan principal on one date.'),
    'credit-card-billing-cycle-and-due-date-india': ('/discover/guide-images/illus-bills-statements.webp', 'Editorial illustration showing credit card statements inspected alongside calendar dates and verification badges', 'Keep statement dates, payment due dates and individual card purchases clean in one timeline.'),
    'save-money-50k-to-1l-salary-india': ('/discover/guide-images/illus-salary-plan.webp', 'Editorial illustration showing payday allocation trays for household essentials, lifestyle wants and monthly reserves', 'Lock savings and annual reserves within 48 hours of salary credit across ₹50k–₹1L incomes.'),
    'track-upi-lite-and-small-payments-india': ('/discover/guide-images/illus-upi-habits.webp', 'Editorial illustration of a phone wallet and daily coffee, auto and small-purchase receipts', 'Count UPI Lite top-ups once OR log itemised snacks after marking wallet loads as self-transfers.'),
    'check-autopay-google-pay-india': ('/discover/guide-images/illus-bills-statements.webp', 'Editorial illustration showing recurring mandate sheets with verified checkmarks and ledger audit lens', 'Review Live, Pending and Completed UPI AutoPay mandates alongside actual bank debits.'),
    'excel-monthly-expenses-sumifs': ('/discover/guide-images/illus-expense-tools.webp', 'Editorial illustration pairing a category spreadsheet grid with a clean transaction ledger card', 'Use strict date bounds in SUMIFS so month-end evening entries never slip out of monthly totals.'),
    'how-much-rent-can-i-afford': ('/discover/guide-images/illus-housing-rent.webp', 'Editorial illustration comparing flat building costs, commute path and house key budget limits', 'Judge total monthly housing cost—base rent plus maintenance, utilities and daily commute.'),
    'how-to-build-emergency-fund-and-sinking-funds': ('/discover/guide-images/illus-emergency-sinking.webp', 'Editorial illustration of stepping-stone monthly reserves building toward a shield emblem', 'Keep emergency cash separate from scheduled sinking funds for predictable yearly renewals.'),
    'how-to-manage-household-expenses-family': ('/discover/guide-images/illus-housing-rent.webp', 'Editorial illustration symbolizing shared household apartment budgeting and clear home boundaries', 'Track shared household bills once in a single-source Family view while keeping internal transfers separate.'),
    'how-to-save-money-from-salary-every-month': ('/discover/guide-images/illus-salary-plan.webp', 'Editorial illustration showing a payday calendar and three neat trays for fixed bills, everyday spend, and growing savings', 'Route salary into commitments and reserves first on payday instead of saving whatever stays left.'),
    'how-to-split-group-expenses-flatmates-and-trips': ('/discover/guide-images/illus-expense-tools.webp', 'Editorial illustration connecting flatmates and trip participants around a fair bill-splitting card', 'Track exact bill participants per item and simplify final repayments without spreadsheet disputes.'),
    'how-to-stop-overspending-on-upi-and-food-delivery': ('/discover/guide-images/illus-upi-habits.webp', 'Editorial illustration contrasting a UPI phone alert and coffee cup with a reusable grocery tote and receipt', 'Compare final checkout rupees paid and separate cooked groceries from convenience food delivery.'),
    'how-to-track-daily-expenses-india': ('/discover/guide-images/illus-upi-habits.webp', 'Editorial illustration of a smartphone ledger beside daily chai, groceries, and paper receipts', 'One 5-minute evening check keeps cash, UPI and card purchases accurate without burnout.'),
    'indian-wedding-budget-calculator': ('/discover/guide-images/illus-wedding-plan.webp', 'Warm editorial illustration with marigold garland, wedding planning notebook, vendor folders, and catering plate', 'Separate fixed vendor quotes, plate minimums and refundable advances before confirming guest counts.'),
    'local-first-vs-cloud-expense-tracker-privacy': ('/discover/guide-images/illus-expense-tools.webp', 'Editorial illustration showing organized ledger data grids alongside multi-device checklists', 'Choose local storage or scheduled cloud sync based on multi-device needs and backup risk.'),
    'manage-30000-salary-india': ('/discover/guide-images/illus-salary-plan.webp', 'Editorial illustration showing a payday calendar and sorting trays for rent, savings, and daily allowance', 'Ring-fence rent and savings first so your remaining daily pool stretches evenly to the next payday.'),
    'monthly-15-minute-money-reset-checklist': ('/discover/guide-images/illus-emergency-sinking.webp', 'Editorial illustration representing balanced monthly financial checks, stepping stones, and steady reserves', 'Fifteen focused minutes at month-end closes missing entries, category shifts, and bill renewals.'),
    'petrol-cost-per-km-calculator': ('/discover/guide-images/illus-commute-fuel.webp', 'Editorial illustration comparing two commute routes for a car and scooter beneath a fuel efficiency dial', 'Calculate real tank-to-tank mileage before choosing between shorter city traffic or longer highway commutes.'),
    'pg-vs-flat-bangalore': ('/discover/guide-images/illus-housing-rent.webp', 'Editorial illustration comparing a modern apartment flat and a furnished studio key linked by commute route', 'Compare recurring PG fees against shared flat rent plus amortized setup and deposit liquidity.'),
    'save-one-lakh-in-one-year': ('/discover/guide-images/illus-salary-plan.webp', 'Editorial illustration of a payday calendar beside growing coin stacks toward a ₹1 lakh target', 'Break ₹1,00,000 into fixed payday milestones and adjust cleanly whenever a contribution shifts.'),
    'total-spent-on-zomato': ('/discover/guide-images/illus-upi-habits.webp', 'Editorial illustration showing digital order receipts, wallet spend arc, and home groceries side by side', 'Net food delivery cost equals checkout totals minus refunds and repaid group meals.'),
    'track-expenses-from-bank-statement': ('/discover/guide-images/illus-bills-statements.webp', 'Editorial illustration of bank statement pages inspected with a magnifying lens and checkmark badges', 'Verify opening-to-closing balance math first, then strip out internal transfers before budgeting.'),
    'track-partial-refunds': ('/discover/guide-images/illus-bills-statements.webp', 'Editorial illustration showing layered order receipts, checkmark tags, and a circular refund return arrow', 'Offset refunds against the original order so net spending stays accurate across calendar months.'),
    'track-upi-cash-and-credit-card-spending-together': ('/discover/guide-images/illus-upi-habits.webp', 'Editorial illustration representing UPI mobile tracking alongside cash receipts and daily purchases', 'Record purchases where consumption happens and exclude ATM withdrawals or card repayments.'),
    'track-work-expense-reimbursements': ('/discover/guide-images/illus-bills-statements.webp', 'Editorial illustration showing verified claim documents and ledger inspection badges', 'Keep paid, submitted, approved and reimbursed amounts separate so company advances never distort personal spend.'),
}


EXTRA_FAQS = {
    'budget-with-irregular-income': [
        ('Should I include pending client invoices in this month’s budget?', 'No. Only allocate cash already cleared in your bank account today; keep unpaid invoices in a conservative forecast list.'),
        ('How do I build an emergency buffer as a freelancer?', 'Compute one lean month of essential bills and automate a fixed percentage of every cleared invoice into a separate reserve until 3–6 months are covered.'),
    ],
    'calculate-personal-net-worth-india': [
        ('Should I list my monthly salary under assets?', 'No. Salary is monthly income flow; only include the unspent bank balance remaining on your valuation date.'),
        ('How often should I update my personal net worth sheet?', 'Once a quarter or during your month-end reset after paying down card statements and checking investment valuations.'),
    ],
    'check-autopay-google-pay-india': [
        ('What does a Live AutoPay mandate mean in Google Pay?', 'It means recurring debit authorization is active; always check the merchant billing schedule and actual bank statement before payday.'),
        ('Can I pause or cancel a loan EMI mandate inside Google Pay?', 'No. Google Pay notes that loan-related mandates cannot be revoked in-app and must be closed directly with the lender.'),
    ],
    'excel-monthly-expenses-sumifs': [
        ('Why does SUMIFS use strictly less-than the first day of next month?', 'When cells hold both date and time, matching <= 31 March at midnight skips purchases timestamped after 00:00 on the 31st.'),
        ('What if my Excel SUMIFS formula returns zero?', 'Verify with ISNUMBER that dates and amounts are real numbers rather than imported text strings, and trim trailing spaces from category labels.'),
    ],
    'how-much-rent-can-i-afford': [
        ('Does the 30% rent rule always work in Indian metro cities?', 'Not always. Subtract fixed EMIs, family support, savings and commute costs first so you get your real maximum rent ceiling.'),
        ('Should security deposit be counted in monthly rent cost?', 'No. Track refundable deposits separately as locked cash upfront while budgeting only rent, maintenance, utilities and unrefunded fees monthly.'),
    ],
    'indian-wedding-budget-calculator': [
        ('Why should contracted minimum plates be checked separately?', 'Even if fewer guests attend, caterers bill at the contracted minimum plate count—reducing guest lists below that floor saves nothing on that quote.'),
        ('Should venue advances be subtracted from total wedding cost?', 'Subtract advances only to see the remaining cash due; the full contracted vendor quote remains the total cost of the event.'),
    ],
    'manage-30000-salary-india': [
        ('Why divide remaining pay by actual days instead of four equal weeks?', 'A 30- or 35-day pay cycle exceeds 28 days, so dividing a monthly pool into four quarters runs out cash before the final week ends.'),
        ('Should ₹3,000 savings come out before or after weekly spending?', 'Move the ₹3,000 savings and bill reserve immediately after salary arrives so everyday UPI spending adapts to what safely remains.'),
    ],
    'petrol-cost-per-km-calculator': [
        ('Why calculate tank-to-tank mileage instead of using brochure numbers?', 'Real daily traffic, AC load and tire pressure reduce mileage meaningfully below test-track claims; two full tank fills reflect actual fuel cost per km.'),
        ('Should toll and parking go inside petrol cost per km?', 'Keep fuel cost per km clean on its own line, then add exact route tolls and parking when comparing two daily commute paths.'),
    ],
    'pg-vs-flat-bangalore': [
        ('When is a PG actually cheaper than a shared Bengaluru flat?', 'For stays under 6–12 months where furniture, broadband, cook/maid setup costs and brokerage outweigh lower shared room rent.'),
        ('How should flatmates handle a vacated room cleanly?', 'Include vacancy-buffer planning before signing a joint lease and track actual shared utility bills rather than informal estimates.'),
    ],
    'save-one-lakh-in-one-year': [
        ('How much do I need per month to save ₹1 lakh from zero?', '₹8,334 a month for 11 months and ₹8,326 in month 12 equals ₹1,00,000 excluding any interest earned.'),
        ('What if I miss one month on a 12-month ₹1 lakh goal?', 'Divide the remaining shortfall across the actual paydays left before your deadline instead of skipping recalculation.'),
    ],
    'total-spent-on-zomato': [
        ('Why does my Zomato order history differ from my bank UPI search?', 'Wallet top-ups, cash orders, split friend paybacks and cross-month refunds explain differences between checkout totals and bank debits.'),
        ('Do delivery fees and packaging charges belong in food spend?', 'Yes—always count final checkout rupees paid minus confirmed refunds and repaid friend shares for your true net food cost.'),
    ],
    'track-expenses-from-bank-statement': [
        ('Do all debits on my bank statement count as expenses?', 'No. Transfers between your own accounts, ATM cash withdrawals and card repayments already covered item-by-item should stay out of spending totals.'),
        ('Why reconcile opening and closing balances first?', 'Confirming Opening + Credits − Debits = Closing ensures no statement rows are reversed, missing or duplicated before categorizing.'),
    ],
    'track-partial-refunds': [
        ('Should a partial order refund be logged as income?', 'No. Deduct confirmed return credits against the original purchase cost so spending reports reflect what you actually kept without inflating income.'),
        ('What if the refund lands in the next calendar month?', 'Keep the bank cash movement dated when received for cash flow, while linking the return reference to the original purchase.'),
    ],
    'track-work-expense-reimbursements': [
        ('Should reimbursable office travel count inside my personal budget?', 'Keep work claim items tagged separately from personal spending categories so delayed company payouts do not distort personal monthly trends.'),
        ('How do I track a partial or lump-sum company payout?', 'Record approved vs rejected amounts per claim row and match each payout against specific invoice numbers until the balance hits zero.'),
    ],
}


CALLOUT_FORMULAS = {
    '50-30-20-budget-rule-india': ('60-20-20 Metro Rule', 'If fixed Needs reach 60% due to city rent, trim Wants to 20% so Savings stays at 20% instead of zero.'),
    'auto-track-expenses-gmail-sms-india': ('On-Device Privacy Rule', 'Raw SMS text, email bodies and OAuth tokens stay on your phone; only reviewed entries saved to your ledger sync.'),
    'best-expense-tracker-app-india': ('The ₹1,100 Sanity Test', '₹80 UPI + ₹120 cash + ₹900 card = ₹1,100 spent. A ₹500 ATM withdrawal + ₹900 card repayment must add ₹0 extra spending.'),
    'budget-with-irregular-income': ('Safe Runway Formula', 'Cash in Bank Today − Essential Bills Due Before Next Conservative Payday = Maximum Safe Discretionary Spend'),
    'credit-card-billing-cycle-and-due-date-india': ('Grace Period Reset Rule', 'Pay 100% Total Amount Due Before Due Date → ₹0 Interest on New Swipes | Pay Minimum Due Only → Daily Interest Accrues Immediately'),
    'save-money-50k-to-1l-salary-india': ('3-Account Payday Split', 'Take-Home Salary − (50% Fixed Essentials + 25–30% SIP & Yearly Reserves) = Remaining Weekly UPI Allowance'),
    'track-upi-lite-and-small-payments-india': ('UPI Lite Double-Count Guard', 'Log Wallet Load Once (Envelope Style) OR Exclude Load as Self-Transfer & Batch Real Snacks — Never Both'),
    'calculate-personal-net-worth-india': ('Net Worth Identity', 'Market Value of Assets Owned Today − Remaining Loan & Card Principal Today = Personal Net Worth'),
    'check-autopay-google-pay-india': ('Payday Reserve Formula', 'Confirmed Live AutoPay Debits + Estimated Variable Bills − Reserved Cash = Net Surplus or Shortfall'),
    'excel-monthly-expenses-sumifs': ('Copyable Month-Safe SUMIFS Formula', '=SUMIFS($C$2:$C$1000,$B$2:$B$1000,E2,$A$2:$A$1000,">="&F2,$A$2:$A$1000,"<"&G2)  — using strict "<" next month 1st includes late-night rows.'),
    'how-much-rent-can-i-afford': ('Personal Rent Ceiling', 'Monthly Take-Home − Non-Housing Essentials − Savings Goal − (Maintenance + Utilities + Commute) = Max Base Rent'),
    'how-to-build-emergency-fund-and-sinking-funds': ('Catch-Up Sinking Formula', '(Upcoming Annual Bill − Cash Already Reserved) ÷ Paydays Remaining Until Due Date = Per-Payday Contribution'),
    'how-to-manage-household-expenses-family': ('Zero-Duplication Household Rule', 'Log every expense once in Personal → Switch Home to Family to combine totals → Keep partner settlements out of expense totals.'),
    'how-to-save-money-from-salary-every-month': ('Payday Savings Identity', 'Take-Home Salary − Fixed Essentials − Due Bills − Annual Sinking Reserves − Flexible Cap = Protected Monthly Savings'),
    'how-to-stop-overspending-on-upi-and-food-delivery': ('Free-Delivery Cost Check', 'Cart ₹240 + ₹35 fee = ₹275 vs Cart ₹240 + ₹80 extra item = ₹320. Paying the ₹35 fee saves ₹45 unless you actually needed that item.'),
    'how-to-track-daily-expenses-india': ('Daily Tracking Formula', 'Passive Bank Alerts (UPI/Card) + 5-Minute 9:30 PM Wallet Check (Cash & Small UPI) = Complete Zero-Leak Ledger'),
    'indian-wedding-budget-calculator': ('Event Cost Formula', 'Fixed Vendor Quotes + (max(Expected Guests, Contract Minimum Plates) × All-In Plate Rate) + Unpriced Contingency Reserve'),
    'manage-30000-salary-india': ('Daily Pool Formula', '(₹30,000 Take-Home − Fixed Commitments − Monthly Savings Reserve) ÷ Days Until Next Payday = Daily Safe Cap'),
    'petrol-cost-per-km-calculator': ('Fuel Cost per Km', '(Odometer 2 − Odometer 1) ÷ Litres Filled = Real Mileage (km/L)  |  Pump Price ÷ Mileage = Fuel Cost per Km'),
    'pg-vs-flat-bangalore': ('Like-for-Like Monthly Formula', 'Monthly Rent + Utilities + Food + Commute + (Non-Refundable Brokerage/Setup ÷ Expected Months Stayed)'),
    'save-one-lakh-in-one-year': ('Goal Catch-Up Formula', '(₹1,00,000 Target − Current Saved Balance) ÷ Paydays Remaining Before Deadline = Exact Deposit Per Payday'),
    'total-spent-on-zomato': ('True Food Delivery Spend', 'Total Order Checkouts Paid (incl. fees & tips) − Confirmed Refunds − Friend Repayments Received = Personal Cost'),
    'track-expenses-from-bank-statement': ('Statement Audit Check', 'Opening Balance + Credits − Debits = Closing Balance; then strip ATM cash, self-transfers & card bill payments.'),
    'track-partial-refunds': ('Net Return Rule', 'Original Order Paid − Confirmed Refund Credit = Real Net Category Cost (link both entries by one order tag).'),
    'track-work-expense-reimbursements': ('Unpaid Claim Formula', 'Approved Claim Amount − Company Payouts Credited = Remaining Reimbursement Owed (track outside personal food/travel).'),
}


SSR_TOOL_OUTPUTS = {
    'salary': '₹9,000 left, about ₹300 per day.',
    'goal': '₹8,400 per payday, rounded up. Adjust the last payment to the remaining gap.',
    'housing': 'The PG costs ₹6,000 less over this stay.',
    'rent': 'Base rent ceiling: ₹14,500',
    'autopay': 'Expected payments: ₹798. Remaining reserve: ₹2',
    'orders': 'Personal spending: ₹3,100',
    'petrol': '₹7 per km. Fuel for all trips: ₹3,360',
    'wedding': '200 plates. Total including reserve: ₹4,50,000',
    'statement': 'Calculated closing balance: ₹16,000. Balances match.',
    'worth': 'Net worth: ₹5,30,000',
}


def render_illustration(slug):
    if slug not in ILLUSTRATIONS:
        return ''
    from html import escape as e
    src, alt, cap = ILLUSTRATIONS[slug]
    return (
        '<figure class="reading-figure reading-illustration">'
        f'<img src="{e(src, quote=True)}" width="960" height="540" loading="lazy" alt="{e(alt, quote=True)}">'
        f'<figcaption>{e(cap)}</figcaption>'
        '</figure>'
    )


def render_callout(slug):
    if slug not in CALLOUT_FORMULAS:
        return ''
    from html import escape as e
    title, body = CALLOUT_FORMULAS[slug]
    return (
        '<div class="callout-formula">'
        f'<strong>{e(title)}</strong>'
        f'<span>{e(body)}</span>'
        '</div>'
    )


def build_faq_schema_node(faqs):
    if not faqs:
        return None
    return {
        '@type': 'FAQPage',
        'mainEntity': [
            {
                '@type': 'Question',
                'name': q,
                'acceptedAnswer': {'@type': 'Answer', 'text': a},
            }
            for q, a in faqs
        ],
    }


