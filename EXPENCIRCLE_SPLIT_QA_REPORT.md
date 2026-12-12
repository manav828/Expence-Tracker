# ExpenCircle Split Functionality QA Report

**Result:** Placeholder accounting and mixed-household settlement calculations passed. The household balance display fix is deployed and verified. A two-account production test confirmed a release blocker in invite joining and placeholder assignment. The personal ledger issue below also remains open.

## Placeholder members and account linking

| Check | Result |
| --- | --- |
| Create placeholders before people join | **Passed live.** The test owner added QA Mira, QA Dev, and QA Leena without separate accounts. All four participants appeared in the expense form. |
| Allocate a share to an unlinked person | **Passed live.** The ₹12,000 hotel bill split across four people at ₹3,000 each. The owner’s individual balance showed ₹9,000 receivable before household grouping. |
| Record a placeholder as the payer or as a settlement representative | **Passed live.** QA Dev paid the ₹4,000 car rental. QA Leena and QA Mira were selectable as the payer and receiver for a partial household settlement, and the history retained their names after reload. |
| Assign a joined account to a specific placeholder | **Failed in production.** QA Guest could open the group immediately after joining, but membership disappeared on refresh. Using the exact placeholder name had the same result. The owner still saw the four original members. |

### Two-account production test

GitHub Actions deployed commit `7cc6ae1`. I confirmed that production served a new web bundle before running the checks. The owner’s Expenses and Settle tabs showed a household balance of ₹0, and Settle displayed “Your household is settled.” The earlier conflicting personal headline is resolved in production. [Deployment run](https://github.com/manav828/Expence-Tracker/actions/runs/46053183494)

| Check | Observed on the deployed build |
| --- | --- |
| Guest joins as QA Guest | The app opened **QA Vacation - Family Split**. The guest saw only their own row, no households, no expenses, and no settlement history. After reload, Split showed no groups. |
| Guest retries using the exact name QA Dev | The app opened the same trip and showed one row labeled QA Dev. The existing ledger and household still did not appear. After reload, Split again showed no groups. |
| Owner checks the original records | The trip still showed four members and ₹16,000 in expenses. QA Dev was still the primary member of Household B and the payer on the ₹4,000 car rental. Both settlement records remained. There was no new guest row to assign, and Household B’s menu offered Edit Members and Disband Group. |

**Release blocker · Join opens the trip before the cloud confirms membership.** The checked-in client calls `addMember` instead of the invite-specific database operation. The checked-in insert policy permits existing members and creators of an owned group to insert a member. The client uses an in-memory row even when the insert fails, then opens the trip. That code path explains the guest-only view and lost membership seen in production. The browser test verified the behavior and did not verify the exact server rejection. [Provider join flow](lib/providers/split_provider.dart#L350) · [Member service](lib/services/split_service.dart#L634) · [SQL invite operation](supabase_schema.sql#L390) · [Member insert policy](supabase_schema.sql#L591)

For your intended workflow, the success condition should be one member row after assignment, with the original member ID, expenses paid, shares, settlements, and household memberships intact. The app should identify the selected placeholder explicitly. Retrying the assignment or reopening the invite should keep the same membership. If the guest already has a separate row, verify both histories are retained and that failures leave both records intact. The existing merge helper rewrites several ledger references, but it does not migrate participant-group or settlement-group memberships before deleting the old row. [Merge helper](lib/services/split_service.dart#L870) · [Group membership schema](supabase_schema.sql#L85)

## Couples and families on vacation

The deployed web test used **QA Vacation - Family Split**. Household A contained the account owner and QA Mira. Household B contained QA Dev and QA Leena. Each expense was split equally among the four people. Combining a household preserved each member’s share and bundled only what needed to be settled between households.

| Step | Expected | Observed |
| --- | --- | --- |
| Owner pays ₹12,000 for the hotel | ₹3,000 per person. Household B owes Household A ₹6,000 after combining. | **Pass.** One ₹6,000 transfer was shown. |
| Combine both households | Four members stay in the group. A member already combined in A cannot be selected for B. | **Pass.** Members showed two combined groups and disabled A’s members while creating B. |
| Use Household A as an expense participant shortcut | Toggling the household removes or restores both people in one action. | **Pass.** Selection changed from 4 of 4 to 2 of 4 and back. The household acted as a shortcut for two individual shares. |
| QA Dev pays ₹4,000 for the car rental | ₹1,000 per person. Household B now owes A ₹4,000. | **Pass.** Both simplified and direct modes showed one ₹4,000 transfer. |
| Record ₹1,500 from QA Leena to QA Mira | Household B still owes A ₹2,500. History names the people who actually paid and received. | **Pass.** The remainder and both selected names were correct. |
| Record the remaining ₹2,500 from QA Dev to the owner | Both household balances reach ₹0 and there is no external payment left. | **Pass.** Both balances reached zero. The two expenses and both settlement records persisted after reload. |

### Issues found in settlement

1. **High · The headline mixes an individual balance with a household amount due.** Immediately after both households reached ₹0, the owner still saw “You receive overall” and **+₹5,500**, alongside “You are owed” **₹0**. The ₹5,500 is the owner’s individual ledger balance and is offset by QA Mira’s −₹5,500 inside the same household. Expenses also said “You are owed ₹5500.” Show **“Your household is settled”** as the main status and keep the individual figures in the expanded breakdown. Use the household names on the transfer row, with the payer and receiver shown as representatives. [Settle view](lib/screens/split/views/split_settle_view.dart#L201) · [Expenses view](lib/screens/split/views/split_expenses_view.dart#L355)
2. **High · Recording someone else’s settlement can create a personal income entry.** The live form had **Save to Personal Expenses** enabled by default even after choosing QA Leena → QA Mira, a transfer involving neither the signed-in owner nor their account. I switched it off for both test records. Source review shows that with the toggle on, the form classifies every settlement where the current name is not the payer as personal income, without requiring the current member to be the receiver. Compare member IDs and offer the toggle only when the signed-in member is the actual payer or receiver. [Settlement form](lib/screens/split/settle_up_screen.dart#L319)
3. **Medium · History labels a manually recorded settlement as UPI.** The two fictional ledger records displayed “Settled via UPI” even though the form did not collect a method and no transfer was made. Use “Recorded settlement” for an unspecified method, or collect the method explicitly. [Settlement history](lib/screens/split/views/split_settle_view.dart#L2235)

## Mixed participant vacation follow-up

**The tested calculations matched the expected balances to the paise.** I ran a seven-expense regression with a couple, a family of four, and two solo travelers. The test entered the expenses through the actual Add Split Expense widget, captured what it submitted at the provider boundary, and passed those records into the production balance and debt functions. I calculated the expected values independently in integer paise. The regression did not use the live database. [Mixed vacation regression](test/mixed_vacation_split_test.dart)

The couple is Asha and Arun. The family is Dev, Diya, Esha, and Evan. Neel and Tara settle individually.

| Expense | Paid by | People charged and expected shares |
| --- | --- | --- |
| Hotel · ₹16,000 | Asha | All eight at ₹2,000 each. |
| Boat · ₹3,600 | Dev | Arun, Diya, Evan, and Neel at ₹900 each. Dev paid but did not take a share. |
| Dinner · ₹2,550 | Neel | Asha, Dev, and Tara at ₹850 each. Neel paid but did not take a share. |
| Market · ₹1,475 | Tara | Asha ₹175, Diya ₹300, Esha ₹450, and Tara ₹550. |
| Cab · ₹1,000.01 | Arun | Arun ₹333.34, Esha ₹333.34, and Neel ₹333.33. |
| Tickets · ₹2,400 | Diya | Asha 50% (₹1,200), Esha 25% (₹600), and Neel 25% (₹600). |
| Snacks · ₹800 | Dev | The four family members at ₹200 each. This creates no debt outside the family. |

Every submitted share map matched the selected participants. The eight individual balances and the four settlement balances matched the independent ledger. Positive values are receivable. Negative values are payable.

| Settlement account | Before payments | After ₹1,500 partial payment | After final payments |
| --- | ---: | ---: | ---: |
| Couple | +₹9,541.67 | +₹8,041.67 | ₹0.00 |
| Family | −₹6,333.34 | −₹4,833.34 | ₹0.00 |
| Neel | −₹1,283.33 | −₹1,283.33 | ₹0.00 |
| Tara | −₹1,925.00 | −₹1,925.00 | ₹0.00 |

Direct mode produced five transfers after removing a circular debt. Simplified mode produced three transfers to the couple while preserving every net balance. The ₹1,500 partial payment went from Esha to Arun, with both acting as alternate representatives. It reduced the family’s payable amount and the couple’s receivable amount by ₹1,500 and updated the selected people’s individual balances. After the remaining three payments, both modes returned zero outstanding transfers.

### Deployed web cross-check

I created **QA Vacation - Mixed Participants** in the dummy account with a couple, a family of four, and one solo traveler. I entered two overlapping expenses on the deployed app and checked the expanded member balances and settlement instructions.

| Step | Expected | Live result |
| --- | --- | --- |
| Dev pays ₹3,600 for the boat. Only Arun, Diya, Evan, and Neel participate. | Each owes ₹900. The couple owes ₹900, the family gets back ₹1,800, and Neel owes ₹900. The owner and Esha have no share. | **Pass.** All amounts matched, including both zero individual balances and Dev’s full ₹3,600 payer credit. |
| The owner pays ₹1,500 for dinner. Only the owner, Dev, and Esha participate. | Each has a ₹500 share. Across both bills, the couple gets back ₹100, the family gets back ₹800, and Neel owes ₹900. | **Pass.** The household and individual balances matched. |
| Compare settlement modes after both expenses. | Direct mode routes ₹900 from Neel to the family and ₹100 from the family to the couple. Simplified mode routes ₹800 from Neel to the family and ₹100 directly from Neel to the couple. | **Pass.** The two modes routed the same net amounts as expected. |

**The headline can incorrectly say the user is settled.** After the boat bill alone, the live Settle headline said **“You are all settled up”** because the signed-in owner personally had no share. The same screen correctly showed a **₹900 pending payment** for the owner’s couple. This confirms the individual-versus-household headline issue can make users believe they have nothing to pay while money is still due. The two dummy expenses remain in the new group. No settlements were recorded in that group.

## Automated verification and remaining coverage

**70 tests passed across six targeted Flutter suites in the initial run.** They covered rounding, debt simplification, combined balances, partial settlements, removing combined-group links, settlement history, and self-settlement guards. The mixed-participant widget regression passed in a separate follow-up run. Some legacy cases deliberately assert known discrepancies, so these passes do not establish that all custom allocation edge cases are valid.

The invite and assignment flow still needs a passing production retest. A successful result means the trip remains visible after reload, both accounts see the same expenses and settlements, and linking QA Guest to QA Dev preserves one member with all of QA Dev’s original records and household membership. The live group and its fictional ledger records remain in the dummy account. The two-account test sent no money or reminders and made no further application code changes after the balance fix was deployed.
