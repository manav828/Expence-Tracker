# ExpenCircle Web UI Audit

ExpenCircle can feel more polished by making the next action and the most important number easy to find. Start with a responsive navigation shell, a shorter Home dashboard, and consistent explanations of who owes what. Keep the existing pine green and focus the visual treatment on the information users need to make a decision.

## Highest priority fixes

1. **Use one balance calculation across Split.** After adding a ₹40 expense split equally between two people, the group list showed “Settled up” while the group’s Settle tab correctly showed ₹20 to receive. The group header also labeled ₹40 as “Available Balance,” which reads like money available to spend. Use “Group spending” for the ₹40 total and “You’re owed ₹20” for the personal balance. Verify the same result in the list and detail after saving, switching tabs, and reloading.
2. **Give the web layout a proper content area.** At 1440 px, cards and the mobile dock stretched across the window, leaving related information far apart. At shorter heights, the fixed dock sat over visible content, and the transaction form required scrolling to reach Save. Use a compact desktop navigation rail, a centered content column, and an in-flow or reserved bottom navigation area at narrow widths. Put modal actions in a fixed footer within the modal.
3. **Make Home answer “How much did I spend?” at a glance.** The first card devoted most of the viewport to a one-category donut. Start with “Spent this month,” a clear amount, and a labeled “Add transaction” action. Follow with recent transactions and any due reminders. Use a short category list at low activity and keep the full charts in Analytics.
4. **Explain empty states with one next step.** Budgets showed “On Track” and a ₹0 remaining gauge before any budget existed. Replace that combination with “Set your first budget” and a button. Apply the same pattern to Reminders, Split, and Photos. Show summary visuals once users have data to interpret.

## Screen by screen

| Screen | Observed friction | Proposed change |
| --- | --- | --- |
| Onboarding and sign-in | The local build shows three full onboarding pages, including SMS capture, which is Android-specific. Sign-in uses nearly the full available width in the observed browser. | Offer a compact “Get started” and a visible “Sign in” entry. Mention SMS on Android or label its availability clearly. Center a narrower sign-in form on desktop, with email and Google as clear paths. |
| Home | “Category Allocation,” “Spend Escalation Trajectory,” and “Recent Verified Ledger” use formal language. The chart showed a ₹5,000 target even though the test account had no category budgets set. | Use “Spending by category,” “Spending over time,” and “Recent transactions.” Show comparisons against a target when the user has set one. Use plain “Spent” and “Income” labels. |
| Add and edit transaction | The same flow uses “Add Spend,” “Spend Amount,” and “Save Spend.” The long receipt section pushes Save below the first view. | Use “Add transaction,” an “Expense / Income” switch, “Amount,” and “Save expense” or “Save income.” Keep amount, date, category, and payment visible. Put receipt and note under “Add details.” Provide a visible close button and keep Save visible when the keyboard opens. |
| Analytics and Ledger | Month arrows, a month menu, “Select Date,” five preset chips, view tabs, search, and filters occupy much of the top of the screen. A single entry displayed “1 transactions.” | Use one date-range control with quick presets inside it. Keep “Transactions,” “Calendar,” and “Breakdown” on one row where they fit. Give transactions more height and format singular counts correctly. |
| Calendar | It repeats the month navigation, labels blank days “Rest,” and shows small rupee threshold labels. | Share the Analytics period control, show day numbers alone on empty dates, and use a legible scale labeled “Daily spending.” Show the selected day and its transactions together. |
| Breakdown | A full donut takes over the view even for one category. | Default to a ranked list with category, amount, and share. Add the chart when there are meaningful comparisons. Keep expenses and income easy to distinguish. |
| Search and filters | Search and Ledger give the same record different titles. Search also exposes sort in two places. | Use the same row everywhere, with payee or note first when present, category and date second, and the amount right-aligned. Keep one Sort control, display applied filters as removable chips, and keep Apply visible. |
| Budgets and Add Budget | The empty health card competes with the empty list. At 25% spent, the overall ring is red while the category card says “Safe” and uses a green bar. The horizontal category picker cuts off the next option. | Give the empty screen one “Set your first budget” action. With budgets present, show each category’s “₹X left” or “₹X over” first. Use consistent status colors and a wrapping or searchable picker. |
| Payment Reminders and Add Reminder | A one-time bill appears under “Monthly Fixed Bills Commitment” and counts as recurring. The card repeats its due status and due date in separate areas. Frequency options wrap in the editor, and the Save button starts below the visible area. | Label the summary according to what it counts. Show “Due tomorrow, 28 Nov” as one line beside the amount. Start the form with bill name, amount, due date, and “Repeats.” Keep Save visible in the footer. |
| Split list and Join Group | Shared-expense promo copy and two floating actions compete with the group list. Join Group uses a large purple callout for a short instruction. | Put “New group” in the page header and “Join with a code” beside it as a secondary action. On group rows, give priority to “You owe” or “You’re owed.” Keep the join screen to a title, one line of instructions, the code, display name, and Join. |
| Create Group | A large cover image field appears before the user’s name and member setup. | Start with the group name and a prefilled display name. Offer “Add people” as the next step with the option to do it later. Place the cover and description under “Customize group.” |
| Group Expenses and Add Expense | The group page shows Add Expense twice and puts auto-sync and fee messaging ahead of the expense list. The group form presents “Paid by” and “Added by” alongside several split options. | Show group spending, personal balance, and a single “Add expense” action in the group header, followed by recent expenses. Default the form to “Split equally” and display the calculated share before Save. Keep custom allocations one click away and show “Added by” as record metadata when appropriate. |
| Settle | A hero, two balance tiles, an “Optimized” badge, and a simplification switch all appear before the actionable balance. | Start with a sentence such as “Demo Member owes you ₹20,” followed by the action appropriate to the payment direction. Put “Reduce number of payments” under balance options with a plain-language explanation. Keep recording a payment distinct from sending a reminder. |
| Members and invites | The page shows two Add Member buttons, a QR action, an Invite action, a promotional card, and several status chips. | Use one “Invite people” menu for link and QR, alongside “Add manually.” Put existing members first. Keep reusable split participants and combined settlements accessible under “Group tools,” with a short explanation of what each changes. |
| Photo Vault | The empty vault shows a generic countdown, storage usage, grid density, and like filters before the first upload. | Make “Upload photos” the first action and explain when a photo expires. Show filters and view controls when photos exist. State expiry in the context of each photo if expiry is tracked per upload. |
| Profile and Settings | Personal storage, export, formatting, and clearing expenses sit together. The export sheet uses “Accumulated Sum” and “1 Records.” Storage describes the browser as “this phone.” | Group Settings under Profile, Preferences, Data, and Account. Place “Clear all expenses” in its own clearly labeled section. Use “Export transactions,” show “1 record,” and use browser-specific storage copy after verifying the persistence behavior. Explain currency availability beside any disabled option. |

## Saved budget and reminder checks

### Budgets

I saved a ₹100 Food & Dining budget against the existing ₹25 expense. Budgets correctly showed ₹75 remaining, 25% used, and “On Track.” The red ring and legend dot look like a warning alongside the green “Safe (25%)” category card. Keep a single compact progress bar for a single category and reserve amber and red for thresholds. Replace “25.0% of monthly ceiling deployed” with “₹25 spent of ₹100” and format “1 Budget” in the singular.

### Payment Reminders

I saved a one-time ₹120 bill titled “UI audit test bill,” due Saturday, 28 November 2026. Upcoming showed “Due Tomorrow,” the exact date, and a visible Mark Paid button. The monthly summary labeled the same bill “1 active recurring commitments.” If that summary includes one-time bills by design, use a label such as “Bills due this month” and keep the counting period explicit. If it is meant to track recurring costs, exclude one-time bills and show them under Upcoming.

### Home with both entries

The reminder appeared directly below the greeting, with its name, amount, Mark Paid, Snooze, and a `1` badge on the bell. Tapping the card opened Payment Reminders. The card leaves out the due date, so its urgency is visible only after opening it. Show the title and amount on the first line and “Due tomorrow, 28 Nov” below. Keep Mark Paid easy to find and give Snooze a readable, reachable target.

The “Budget Safeguards” card appeared beneath the reminder and showed ₹25 / ₹100 (25%). Manage opened Budgets. Rename the card “Budgets,” lead with “₹75 left in Food & Dining,” and keep the progress bar as supporting detail. A compact reminder row and budget row would give Home room for its spending total and recent transactions without several competing cards.

## Visual direction

- Keep pine green for the main action, with neutral surfaces and readable text for the rest of the page. Use amber or red for statuses that need attention, paired with explicit labels. Reserve illustration for onboarding or a first-use state.
- Use a consistent heading scale, spacing, card radius, and form style. Use subtle borders on lists and reserve elevation for overlays. Align currency amounts and use tabular numerals to make values easy to compare. Remove badges such as “1 Segments,” “PRO,” and “0% Fees” where they add no decision-making value.
- At desktop width, start with a roughly 1,100–1,200 px content area and use two columns where related information belongs side by side. At phone width, keep one column, give icon-only controls accessible names, and keep the bottom bar clear of the content. Use a centered dialog on desktop and a bottom sheet on mobile, with the same field order and action labels.

## Implementation order

1. **Navigation, transaction forms, and balance accuracy.** Build the responsive shell, keep form actions reachable, and make Split show the same amount and status everywhere.
2. **Home, Analytics, and empty states.** Simplify Home, consolidate date controls, reuse one transaction row, and redesign the first-use states for budgets and reminders.
3. **Group tools and visual polish.** Simplify Members and Photos, refine Settings language, and apply common type, spacing, color, and focus styles across the screens.

Before shipping, check the first viewport at 390×844, 718×626, and 1440×900. Confirm that a first-time user can record an expense, find it again, set a budget, and explain who owes whom. Repeat with empty, single-record, and populated accounts. Use the keyboard to open, fill, save, and dismiss a form, and verify that focus returns to the opening button.

## Audit coverage

The live walkthrough used the signed-in deployed web app, whose Settings footer displayed version 1.0.2. Onboarding and sign-in were reviewed on the local build. The dummy account contains the ₹25 Food & Dining transaction, “UI Audit Test Group” with one fictional participant and a ₹40 equal split, the ₹100 category budget, and the ₹120 one-time reminder. The follow-up verified the saved budget and reminder on their own pages and on Home at 518×626. Near-limit and overspent budgets, Mark Paid and Snooze behavior, media uploads, invite redemption, actual settlements, and Android-only flows still need separate verification.
