/* Group Trip & Flatmate Bill Splitter — zero signup, runs locally in browser */
(() => {
  const PRESET_TRIP = {
    title: 'Jaipur Weekend Trip',
    people: ['You', 'Priya', 'Dev', 'Maya'],
    expenses: [
      { id: 1, title: 'Airport cab (4 riders)', amount: 800, paidBy: 'You', mode: 'equal', shares: { You: 200, Priya: 200, Dev: 200, Maya: 200 } },
      { id: 2, title: 'Dinner (Maya skipped)', amount: 1200, paidBy: 'You', mode: 'equal', shares: { You: 400, Priya: 400, Dev: 400 } },
      { id: 3, title: 'Fort tickets & guide', amount: 1500, paidBy: 'Priya', mode: 'equal', shares: { You: 500, Priya: 500, Dev: 500 } },
    ],
  };

  const PRESET_FLATMATE = {
    title: '3BHK Flatmate Monthly Split',
    people: ['Rohan', 'Karan', 'Aman'],
    expenses: [
      { id: 1, title: 'Room-size weighted rent', amount: 27000, paidBy: 'Rohan', mode: 'unequal', shares: { Rohan: 10000, Karan: 9000, Aman: 8000 } },
      { id: 2, title: 'Cook, maid & broadband', amount: 4800, paidBy: 'Karan', mode: 'equal', shares: { Rohan: 1600, Karan: 1600, Aman: 1600 } },
      { id: 3, title: 'Shared kitchen groceries', amount: 2700, paidBy: 'Aman', mode: 'equal', shares: { Rohan: 900, Karan: 900, Aman: 900 } },
    ],
  };

  const rupees = n => '₹' + (Math.round((Number(n) || 0) * 100) / 100).toLocaleString('en-IN', { maximumFractionDigits: 2 });

  const toPaise = n => Math.round((Number(n) || 0) * 100);
  const fromPaise = p => Math.round(p) / 100;

  function computeEqualSharesPaise(totalPaise, participants) {
    if (!participants.length) return {};
    const base = Math.floor(totalPaise / participants.length);
    let rem = totalPaise - base * participants.length;
    const out = {};
    for (const name of participants) {
      const extra = rem > 0 ? 1 : 0;
      if (rem > 0) rem--;
      out[name] = base + extra;
    }
    return out;
  }

  function computeBalancesAndDebts(people, expenses, simplify) {
    const paidP = Object.fromEntries(people.map(p => [p, 0]));
    const shareP = Object.fromEntries(people.map(p => [p, 0]));
    const pairwise = {};

    for (const exp of expenses) {
      const payer = exp.paidBy;
      if (!people.includes(payer)) continue;
      let totalP = toPaise(exp.amount);
      if (totalP <= 0) continue;
      paidP[payer] += totalP;

      for (const [member, amt] of Object.entries(exp.shares)) {
        if (!people.includes(member)) continue;
        const sP = toPaise(amt);
        if (sP <= 0) continue;
        shareP[member] += sP;
        if (member !== payer) {
          pairwise[`${member}->${payer}`] = (pairwise[`${member}->${payer}`] || 0) + sP;
        }
      }
    }

    const netP = {};
    for (const p of people) netP[p] = paidP[p] - shareP[p];

    const transfers = [];
    if (simplify) {
      const debtors = people
        .filter(p => netP[p] < -1)
        .map(p => ({ name: p, amt: -netP[p] }))
        .sort((a, b) => b.amt - a.amt);
      const creditors = people
        .filter(p => netP[p] > 1)
        .map(p => ({ name: p, amt: netP[p] }))
        .sort((a, b) => b.amt - a.amt);

      let i = 0, j = 0;
      while (i < debtors.length && j < creditors.length) {
        const pay = Math.min(debtors[i].amt, creditors[j].amt);
        if (pay >= 1) {
          transfers.push({ from: debtors[i].name, to: creditors[j].name, amount: fromPaise(pay) });
        }
        debtors[i].amt -= pay;
        creditors[j].amt -= pay;
        if (debtors[i].amt <= 1) i++;
        if (creditors[j].amt <= 1) j++;
      }
    } else {
      const seen = new Set();
      for (const a of people) {
        for (const b of people) {
          if (a === b) continue;
          const pairKey = [a, b].sort().join('|');
          if (seen.has(pairKey)) continue;
          seen.add(pairKey);
          const diff = (pairwise[`${a}->${b}`] || 0) - (pairwise[`${b}->${a}`] || 0);
          if (diff > 1) transfers.push({ from: a, to: b, amount: fromPaise(diff) });
          else if (diff < -1) transfers.push({ from: b, to: a, amount: fromPaise(-diff) });
        }
      }
    }

    return { paidP, shareP, netP, transfers };
  }

  const root = document.querySelector('[data-bill-splitter]');
  if (!root) return;

  const groupNameInput = root.querySelector('#split-group-title');
  const peopleListEl = root.querySelector('#people-list');
  const addPersonInput = root.querySelector('#new-person-name');
  const addPersonBtn = root.querySelector('#add-person-btn');
  const expTitleEl = root.querySelector('#exp-title');
  const expAmtEl = root.querySelector('#exp-amount');
  const expPayerEl = root.querySelector('#exp-payer');
  const expModeEl = root.querySelector('#exp-mode');
  const equalChecksEl = root.querySelector('#equal-participants');
  const unequalWrapEl = root.querySelector('#unequal-inputs');
  const addExpenseBtn = root.querySelector('#add-expense-btn');
  const expFormErrorEl = root.querySelector('#exp-form-error');
  const expensesBodyEl = root.querySelector('#expenses-tbody');
  const simplifyToggle = root.querySelector('#simplify-toggle');
  const balancesBodyEl = root.querySelector('#balances-tbody');
  const transfersEl = root.querySelector('#settlement-transfers');
  const whatsappPreviewEl = root.querySelector('#whatsapp-summary');
  const copySummaryBtn = root.querySelector('#copy-whatsapp-btn');
  const copyStatusEl = root.querySelector('#copy-status');

  let state = clonePreset(PRESET_TRIP);
  let nextId = 10;

  function clonePreset(preset) {
    return {
      title: preset.title,
      people: [...preset.people],
      expenses: preset.expenses.map(e => ({ ...e, shares: { ...e.shares } })),
    };
  }

  function renderPeopleControls() {
    peopleListEl.innerHTML = '';
    const prevPayer = expPayerEl.value;
    expPayerEl.innerHTML = '';

    state.people.forEach(person => {
      const chip = document.createElement('span');
      chip.className = 'person-chip';
      chip.textContent = person;
      if (state.people.length > 2) {
        const rm = document.createElement('button');
        rm.type = 'button';
        rm.setAttribute('aria-label', `Remove ${person}`);
        rm.textContent = '×';
        rm.addEventListener('click', () => {
          state.people = state.people.filter(p => p !== person);
          state.expenses = state.expenses
            .filter(exp => exp.paidBy !== person)
            .map(exp => {
              const { [person]: _, ...rest } = exp.shares;
              return { ...exp, shares: rest };
            });
          renderAll();
        });
        chip.appendChild(rm);
      }
      peopleListEl.appendChild(chip);

      const opt = document.createElement('option');
      opt.value = person;
      opt.textContent = person;
      if (person === prevPayer) opt.selected = true;
      expPayerEl.appendChild(opt);
    });

    renderSplitModeInputs();
  }

  function renderSplitModeInputs() {
    const mode = expModeEl.value;
    if (mode === 'equal') {
      equalChecksEl.hidden = false;
      unequalWrapEl.hidden = true;
      equalChecksEl.innerHTML = '';
      for (const p of state.people) {
        const lbl = document.createElement('label');
        lbl.className = 'check-pill';
        const cb = document.createElement('input');
        cb.type = 'checkbox';
        cb.value = p;
        cb.checked = true;
        lbl.append(cb, document.createTextNode(p));
        equalChecksEl.appendChild(lbl);
      }
    } else {
      equalChecksEl.hidden = true;
      unequalWrapEl.hidden = false;
      unequalWrapEl.innerHTML = '';
      const total = Number(expAmtEl.value) || 0;
      const even = state.people.length ? Math.round((total / state.people.length) * 100) / 100 : 0;
      for (const p of state.people) {
        const row = document.createElement('label');
        row.className = 'custom-split-row';
        const nameSpan = document.createElement('span');
        nameSpan.textContent = p;
        const shareInput = document.createElement('input');
        shareInput.type = 'number';
        shareInput.className = 'tool-input';
        shareInput.min = '0';
        shareInput.step = 'any';
        shareInput.setAttribute('data-share-for', p);
        shareInput.value = even || '';
        row.append(nameSpan, shareInput);
        unequalWrapEl.appendChild(row);
      }
    }
  }

  function renderExpensesTable() {
    expensesBodyEl.innerHTML = '';
    if (!state.expenses.length) {
      expensesBodyEl.innerHTML = '<tr><td colspan="5" style="color:var(--muted)">No shared bills added yet. Add a bill above to calculate balances.</td></tr>';
      return;
    }
    for (const exp of state.expenses) {
      const tr = document.createElement('tr');
      const splitList = Object.entries(exp.shares)
        .filter(([, amt]) => amt > 0)
        .map(([n, amt]) => `${n} (${rupees(amt)})`)
        .join(', ');

      tr.innerHTML = `<td><strong>${escapeHtml(exp.title)}</strong></td>
        <td><strong>${rupees(exp.amount)}</strong></td>
        <td>${escapeHtml(exp.paidBy)}</td>
        <td style="font-size:.82rem;color:var(--muted)">${escapeHtml(splitList)}</td>`;
      const tdAct = document.createElement('td');
      const delBtn = document.createElement('button');
      delBtn.type = 'button';
      delBtn.className = 'tool-btn ghost small';
      delBtn.textContent = 'Remove';
      delBtn.addEventListener('click', () => {
        state.expenses = state.expenses.filter(e => e.id !== exp.id);
        renderResults();
      });
      tdAct.appendChild(delBtn);
      tr.appendChild(tdAct);
      expensesBodyEl.appendChild(tr);
    }
  }

  function escapeHtml(text) {
    const div = document.createElement('div');
    div.textContent = text;
    return div.innerHTML;
  }

  function renderResults() {
    renderExpensesTable();
    const simplify = simplifyToggle.checked;
    const { paidP, shareP, netP, transfers } = computeBalancesAndDebts(state.people, state.expenses, simplify);

    balancesBodyEl.innerHTML = '';
    for (const p of state.people) {
      const net = fromPaise(netP[p]);
      const badgeClass = net > 0.01 ? 'is-expense' : (net < -0.01 ? 'is-excluded' : 'is-credit');
      const netText = net > 0.01 ? `+${rupees(net)} (Gets back)` : (net < -0.01 ? `-${rupees(-net)} (Owes)` : 'Settled ₹0');
      const tr = document.createElement('tr');
      tr.innerHTML = `<td><strong>${escapeHtml(p)}</strong></td>
        <td>${rupees(fromPaise(paidP[p]))}</td>
        <td>${rupees(fromPaise(shareP[p]))}</td>
        <td><span class="tool-badge ${badgeClass}">${netText}</span></td>`;
      balancesBodyEl.appendChild(tr);
    }

    transfersEl.innerHTML = '';
    if (!transfers.length) {
      transfersEl.innerHTML = '<p style="margin:0;color:var(--muted)">Everyone is all settled up.</p>';
    } else {
      for (const t of transfers) {
        const card = document.createElement('div');
        card.className = 'settlement-card';
        card.innerHTML = `<span><strong>${escapeHtml(t.from)}</strong> pays <strong>${escapeHtml(t.to)}</strong></span><strong>${rupees(t.amount)}</strong>`;
        transfersEl.appendChild(card);
      }
    }

    const totalSpend = state.expenses.reduce((s, e) => s + e.amount, 0);
    const title = groupNameInput.value.trim() || state.title;
    const transferLines = transfers.length
      ? transfers.map(t => `• ${t.from} → ${t.to}: ${rupees(t.amount)}`).join('\n')
      : '• All settled up (₹0 due)';
    const expenseLines = state.expenses
      .map(e => `• ${e.title}: ${rupees(e.amount)} (Paid by ${e.paidBy})`)
      .join('\n');

    whatsappPreviewEl.value =
      `*${title}* · Total ${rupees(totalSpend)}\n\n` +
      `*Bills:*\n${expenseLines || '• None'}\n\n` +
      `*Settle up (${simplify ? 'Simplified' : 'Direct'}):*\n${transferLines}\n\n` +
      `Split cleanly with ExpenCircle: https://www.expencircle.com/tools/trip-bill-splitter`;
  }

  function renderAll() {
    groupNameInput.value = state.title;
    renderPeopleControls();
    renderResults();
  }

  addPersonBtn.addEventListener('click', () => {
    const name = addPersonInput.value.trim();
    if (!name || state.people.includes(name)) return;
    state.people.push(name);
    addPersonInput.value = '';
    renderPeopleControls();
    renderResults();
  });

  expModeEl.addEventListener('change', renderSplitModeInputs);
  simplifyToggle.addEventListener('change', renderResults);
  groupNameInput.addEventListener('input', () => {
    state.title = groupNameInput.value;
    renderResults();
  });

  addExpenseBtn.addEventListener('click', () => {
    expFormErrorEl.textContent = '';
    const title = expTitleEl.value.trim();
    const amount = Number(expAmtEl.value);
    const paidBy = expPayerEl.value;
    if (!title || !Number.isFinite(amount) || amount <= 0) {
      expFormErrorEl.textContent = 'Enter a bill description and a positive rupee amount.';
      return;
    }

    let shares = {};
    if (expModeEl.value === 'equal') {
      const checked = [...equalChecksEl.querySelectorAll('input:checked')].map(cb => cb.value);
      if (!checked.length) {
        expFormErrorEl.textContent = 'Select at least one person sharing this bill.';
        return;
      }
      const sharesP = computeEqualSharesPaise(toPaise(amount), checked);
      for (const [k, v] of Object.entries(sharesP)) shares[k] = fromPaise(v);
    } else {
      let sumP = 0;
      for (const inp of unequalWrapEl.querySelectorAll('input[data-share-for]')) {
        const person = inp.dataset.shareFor;
        const valP = toPaise(inp.value);
        if (valP < 0) {
          expFormErrorEl.textContent = 'Shares cannot be negative.';
          return;
        }
        if (valP > 0) shares[person] = fromPaise(valP);
        sumP += valP;
      }
      const targetP = toPaise(amount);
      if (Math.abs(sumP - targetP) > 1) {
        expFormErrorEl.textContent = `Custom shares total ${rupees(fromPaise(sumP))}, but the bill is ${rupees(amount)}.`;
        return;
      }
    }

    state.expenses.push({
      id: ++nextId,
      title,
      amount,
      paidBy,
      mode: expModeEl.value,
      shares,
    });
    expTitleEl.value = '';
    expAmtEl.value = '';
    renderSplitModeInputs();
    renderResults();
  });

  root.querySelector('#preset-trip').addEventListener('click', () => {
    state = clonePreset(PRESET_TRIP);
    renderAll();
  });
  root.querySelector('#preset-flatmate').addEventListener('click', () => {
    state = clonePreset(PRESET_FLATMATE);
    renderAll();
  });
  root.querySelector('#preset-reset').addEventListener('click', () => {
    state = { title: 'New Shared Group', people: ['Person 1', 'Person 2'], expenses: [] };
    renderAll();
  });

  copySummaryBtn.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(whatsappPreviewEl.value);
      copyStatusEl.textContent = 'Copied summary for WhatsApp / group chat.';
    } catch {
      whatsappPreviewEl.select();
      copyStatusEl.textContent = 'Summary highlighted—press Ctrl+C to copy.';
    }
  });

  renderAll();
})();
