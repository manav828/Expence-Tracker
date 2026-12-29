/* 100% Client-Side Indian Bank Statement CSV / Text Classifier — zero uploads */
(() => {
  const SAMPLE_STATEMENT = `Date,Narration,Debit,Credit
01/12/2026,NEFT/Salary Credit ABC Tech Pvt Ltd,,65000.00
02/12/2026,UPI/489201/Swiggy Order Bengaluru,385.00,
03/12/2026,UPI/489412/Blinkit Grocery Essentials,1240.00,
04/12/2026,ATM WDL HDFC Koramangala Cash,3000.00,
05/12/2026,NEFT/Own Account Savings Sweep Self,15000.00,
06/12/2026,UPI/CRED Club Credit Card Bill Pay,8450.00,
08/12/2026,UPI/Uber India Trip Airport,540.00,
10/12/2026,SI/Netflix India AutoPay Mandate,649.00,
12/12/2026,UPI/Apollo Pharmacy Medicines,460.00,
14/12/2026,UPI/Zomato Order Reversal Refund,,240.00`;

  const EXPENSE_CATEGORIES = [
    'Food & Dining',
    'Groceries',
    'Transport & Fuel',
    'Bills & Subscriptions',
    'Shopping',
    'Health & Pharmacy',
    'Other Expenses',
  ];

  const EXCLUDED_TYPES = [
    'Self-Transfer',
    'ATM Cash Withdrawal',
    'Card Bill Repayment',
    'Income / Credit',
    'Refund Credit',
  ];

  const rupees = n => '₹' + (Math.round((Number(n) || 0) * 100) / 100).toLocaleString('en-IN', { maximumFractionDigits: 2 });

  function parseNumber(val) {
    if (typeof val === 'number') return Number.isFinite(val) ? val : 0;
    const cleaned = String(val || '').replace(/[₹,\s]/g, '').replace(/Cr$|Dr$/i, '');
    const num = parseFloat(cleaned);
    return Number.isFinite(num) ? Math.abs(num) : 0;
  }

  function splitCsvLine(line, delimiter) {
    const out = [];
    let cur = '';
    let inQuotes = false;
    for (let i = 0; i < line.length; i++) {
      const ch = line[i];
      if (ch === '"') {
        if (inQuotes && line[i + 1] === '"') {
          cur += '"';
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch === delimiter && !inQuotes) {
        out.push(cur.trim());
        cur = '';
      } else {
        cur += ch;
      }
    }
    out.push(cur.trim());
    return out;
  }

  function classifyRow(narration, isCredit) {
    const low = narration.toLowerCase();
    if (isCredit) {
      if (/(refund|reversal|reversed|cashback|return)/i.test(low)) {
        return { status: 'credit', bucket: 'Refund Credit' };
      }
      return { status: 'credit', bucket: 'Income / Credit' };
    }
    if (/(\batm\b|atm\s*wdl|atm\s*cash|cash\s*withdraw|withdrawn\s+from\s+atm|nwd-|atw-|self\s*wdl)/i.test(low)) {
      return { status: 'excluded', bucket: 'ATM Cash Withdrawal' };
    }
    if (/(own account|self transfer|to self|savings sweep|internal trf|my savings)/i.test(low)) {
      return { status: 'excluded', bucket: 'Self-Transfer' };
    }
    if (/(cred club|cred pay|credit card bill|cc bill|cc payment|card bill|card repayment|bbps.*card)/i.test(low)) {
      return { status: 'excluded', bucket: 'Card Bill Repayment' };
    }
    if (/(swiggy|zomato|eatsure|dominos|pizza|mcdonald|kfc|starbucks|cafe|chai|coffee|bakery|restaurant|dining|biryani|mess)/i.test(low)) {
      return { status: 'expense', bucket: 'Food & Dining' };
    }
    if (/(blinkit|zepto|instamart|bigbasket|dmart|kirana|grocery|groceries|supermarket|vegetables|milk|dairy|nature.?s basket|more retail)/i.test(low)) {
      return { status: 'expense', bucket: 'Groceries' };
    }
    if (/(uber|ola|rapido|metro|irctc|rail|petrol|diesel|hpcl|bpcl|indianoil|shell|fastag|toll|parking|cab|auto|indigo|vistara|air india|makemytrip)/i.test(low)) {
      return { status: 'expense', bucket: 'Transport & Fuel' };
    }
    if (/(jio|airtel|vi |vodafone|bsnl|netflix|spotify|prime|youtube|hotstar|apple|google play|electricity|bescom|tata power|mahadiscom|adani|broadband|act |fibernet|gas|lpg|indane|bharatgas|recharge|autopay|mandate|rent|society|maintenance)/i.test(low)) {
      return { status: 'expense', bucket: 'Bills & Subscriptions' };
    }
    if (/(apollo|1mg|pharmeasy|medplus|pharmacy|chemist|hospital|clinic|diagnostic|pathology|doctor|medical|dentist)/i.test(low)) {
      return { status: 'expense', bucket: 'Health & Pharmacy' };
    }
    if (/(amazon|flipkart|myntra|ajio|nykaa|meesho|decathlon|ikea|croma|reliance|vijay sales|zudio|westside|uniqlo)/i.test(low)) {
      return { status: 'expense', bucket: 'Shopping' };
    }
    return { status: 'expense', bucket: 'Other Expenses' };
  }

  function parseInput(rawText) {
    const lines = rawText.split(/\r?\n/).map(l => l.trim()).filter(Boolean);
    if (!lines.length) return [];

    // Try structured delimited CSV/TSV first
    const first = lines[0];
    const delimiter = first.includes('\t') ? '\t' : (first.includes(',') ? ',' : null);
    const rows = [];

    if (delimiter) {
      const headerCols = splitCsvLine(first, delimiter).map(h => h.toLowerCase());
      const dateIdx = headerCols.findIndex(h => /(date|dt|time)/.test(h));
      const descIdx = headerCols.findIndex(h => /(narration|description|particular|remark|merchant|detail)/.test(h));
      const debitIdx = headerCols.findIndex(h => /(debit|withdraw|dr amt|outflow)/.test(h));
      const creditIdx = headerCols.findIndex(h => /(credit|deposit|cr amt|inflow)/.test(h));
      const amtIdx = headerCols.findIndex(h => /^amount/.test(h));
      const typeIdx = headerCols.findIndex(h => /(type|dr\/cr|cr\/dr)/.test(h));
      const hasHeader = descIdx !== -1 || debitIdx !== -1 || amtIdx !== -1;

      const startRow = hasHeader ? 1 : 0;
      for (let i = startRow; i < lines.length; i++) {
        const cols = splitCsvLine(lines[i], delimiter);
        if (cols.length < 2) continue;
        const narration = (descIdx !== -1 ? cols[descIdx] : cols[1]) || cols[0];
        if (!narration || /^(opening|closing|total|statement summary)/i.test(narration.trim())) continue;

        let amount = 0;
        let isCredit = false;
        if (debitIdx !== -1 || creditIdx !== -1) {
          const deb = debitIdx !== -1 ? parseNumber(cols[debitIdx]) : 0;
          const cr = creditIdx !== -1 ? parseNumber(cols[creditIdx]) : 0;
          if (cr > 0 && deb === 0) {
            amount = cr;
            isCredit = true;
          } else {
            amount = deb;
          }
        } else if (amtIdx !== -1) {
          const rawAmt = String(cols[amtIdx] || '');
          amount = parseNumber(rawAmt);
          const typeVal = typeIdx !== -1 ? String(cols[typeIdx] || '').toLowerCase() : rawAmt.toLowerCase();
          isCredit = /\bcr\b|credit/.test(typeVal);
        } else {
          const numbers = cols.slice(1).map(parseNumber).filter(n => n > 0);
          amount = numbers[0] || 0;
          isCredit = /\bcr\b/i.test(lines[i]);
        }

        if (amount <= 0) continue;
        const date = dateIdx !== -1 ? (cols[dateIdx] || '') : (cols[0] || '');
        const cls = classifyRow(narration, isCredit);
        rows.push({
          id: i,
          date: date.slice(0, 20),
          narration,
          amount,
          status: cls.status,
          bucket: cls.bucket,
        });
      }
      if (rows.length) return rows;
    }

    // Fallback: freeform statement / bank SMS line parser
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i];
      if (/^(opening|closing|statement summary)/i.test(line)) continue;
      // 1) Prefer explicit currency amounts (pick first so trailing "Avl Bal Rs.X" does not override spend).
      const currMatches = [...line.matchAll(/(?:₹|rs\.?|inr)\s*([\d,]+(?:\.\d{1,2})?)/gi)]
        .map(m => parseNumber(m[1]))
        .filter(v => v > 0);
      let amount = currMatches[0] || 0;
      if (!amount) {
        // 2) Strip dates, times, masked A/C digits, and reference IDs before reading bare amounts.
        const scrubbed = line
          .replace(/\b\d{1,2}[/-]\d{1,2}[/-]\d{2,4}\b/g, ' ')
          .replace(/\b\d{1,2}:\d{2}(?::\d{2})?\b/g, ' ')
          .replace(/(?:[*xX]{2,}\d+|\ba\/c\s*[*\dxX]+|\b(?:utr|ref|txn|id)[:#\s-]*\d+)/gi, ' ');
        const bareMatches = [...scrubbed.matchAll(/\b([\d,]+(?:\.\d{1,2})?)\b/g)]
          .map(m => parseNumber(m[1]))
          .filter(v => v > 0);
        amount = bareMatches[bareMatches.length - 1] || 0;
      }
      if (amount <= 0) continue;
      const dateMatch = line.match(/\b(\d{1,2}[/-]\d{1,2}[/-]\d{2,4})\b/);
      const isCredit = /(credited|\bcr\b|received|refund|deposit)/i.test(line) && !/(debited|\bdr\b|paid|spent)/i.test(line);
      const cls = classifyRow(line, isCredit);
      rows.push({
        id: i,
        date: dateMatch ? dateMatch[1] : 'Recent',
        narration: line.slice(0, 90),
        amount,
        status: cls.status,
        bucket: cls.bucket,
      });
    }
    return rows;
  }

  function statusForBucket(bucket) {
    if (bucket === 'Income / Credit' || bucket === 'Refund Credit') return 'credit';
    if (bucket === 'Self-Transfer' || bucket === 'ATM Cash Withdrawal' || bucket === 'Card Bill Repayment') return 'excluded';
    return 'expense';
  }

  function escapeCsvCell(val) {
    const str = String(val ?? '');
    const safe = /^[=+\-@\t\r]/.test(str) ? "'" + str : str;
    return '"' + safe.replace(/"/g, '""') + '"';
  }

  const root = document.querySelector('[data-statement-classifier]');
  if (!root) return;

  const inputEl = root.querySelector('#statement-input');
  const fileEl = root.querySelector('#statement-file');
  const dropEl = root.querySelector('#statement-dropzone');
  const kpiExpenseEl = root.querySelector('#kpi-expense');
  const kpiExcludedEl = root.querySelector('#kpi-excluded');
  const kpiCreditEl = root.querySelector('#kpi-credit');
  const kpiCountEl = root.querySelector('#kpi-count');
  const barsEl = root.querySelector('#category-bars');
  const tbodyEl = root.querySelector('#statement-rows');
  const emptyEl = root.querySelector('#statement-empty');
  const statusEl = root.querySelector('#classifier-status');
  const downloadBtn = root.querySelector('#download-clean-csv');

  let stateRows = [];

  function renderSummary() {
    let expTotal = 0;
    let excTotal = 0;
    let crTotal = 0;
    let expCount = 0;
    const byCat = {};

    for (const r of stateRows) {
      if (r.status === 'expense') {
        expTotal += r.amount;
        expCount++;
        byCat[r.bucket] = (byCat[r.bucket] || 0) + r.amount;
      } else if (r.status === 'excluded') {
        excTotal += r.amount;
      } else {
        crTotal += r.amount;
      }
    }

    kpiExpenseEl.textContent = rupees(expTotal);
    kpiExcludedEl.textContent = rupees(excTotal);
    kpiCreditEl.textContent = rupees(crTotal);
    kpiCountEl.textContent = `${expCount} purchases (${stateRows.length} rows)`;

    const sortedCats = Object.entries(byCat).sort((a, b) => b[1] - a[1]);
    if (!sortedCats.length) {
      barsEl.innerHTML = '<p style="margin:0;color:var(--muted);font-size:.88rem">No purchase expenses matched yet. Paste rows or adjust categories below.</p>';
    } else {
      barsEl.innerHTML = '<strong style="font-size:.9rem">Spending by category (after removing transfers &amp; card bills)</strong>' +
        sortedCats.map(([cat, amt]) => {
          const pct = expTotal > 0 ? Math.round((amt / expTotal) * 100) : 0;
          return `<div class="tool-bar-row"><span>${cat}</span><div class="tool-bar-track"><div class="tool-bar-fill" style="width:${pct}%"></div></div><strong>${rupees(amt)} (${pct}%)</strong></div>`;
        }).join('');
    }
    downloadBtn.disabled = stateRows.length === 0;
  }

  function renderTable() {
    emptyEl.hidden = stateRows.length > 0;
    tbodyEl.innerHTML = '';
    const allBuckets = [...EXPENSE_CATEGORIES, ...EXCLUDED_TYPES];

    for (const row of stateRows) {
      const tr = document.createElement('tr');
      const badgeClass = row.status === 'expense' ? 'is-expense' : (row.status === 'excluded' ? 'is-excluded' : 'is-credit');
      const statusText = row.status === 'expense' ? 'Expense' : (row.status === 'excluded' ? 'Excluded' : 'Credit');

      const tdDate = document.createElement('td');
      tdDate.textContent = row.date || '—';

      const tdDesc = document.createElement('td');
      tdDesc.textContent = row.narration;

      const tdAmt = document.createElement('td');
      tdAmt.innerHTML = `<strong>${rupees(row.amount)}</strong>`;

      const tdStatus = document.createElement('td');
      tdStatus.innerHTML = `<span class="tool-badge ${badgeClass}">${statusText}</span>`;

      const tdBucket = document.createElement('td');
      const sel = document.createElement('select');
      sel.className = 'tool-select';
      sel.setAttribute('aria-label', `Classification for ${row.narration}`);
      for (const b of allBuckets) {
        const opt = document.createElement('option');
        opt.value = b;
        opt.textContent = b;
        if (b === row.bucket) opt.selected = true;
        sel.appendChild(opt);
      }
      sel.addEventListener('change', () => {
        row.bucket = sel.value;
        row.status = statusForBucket(sel.value);
        tdStatus.innerHTML = `<span class="tool-badge ${row.status === 'expense' ? 'is-expense' : (row.status === 'excluded' ? 'is-excluded' : 'is-credit')}">${row.status === 'expense' ? 'Expense' : (row.status === 'excluded' ? 'Excluded' : 'Credit')}</span>`;
        renderSummary();
      });
      tdBucket.appendChild(sel);

      tr.append(tdDate, tdDesc, tdAmt, tdStatus, tdBucket);
      tbodyEl.appendChild(tr);
    }
    renderSummary();
  }

  function analyzeCurrentText() {
    stateRows = parseInput(inputEl.value);
    renderTable();
    statusEl.textContent = stateRows.length
      ? `Analysed ${stateRows.length} statement lines locally inside your browser.`
      : 'No valid rows detected. Try loading the sample or pasting CSV/SMS lines.';
  }

  root.querySelector('#analyze-statement').addEventListener('click', analyzeCurrentText);
  root.querySelector('#load-sample-statement').addEventListener('click', () => {
    inputEl.value = SAMPLE_STATEMENT;
    analyzeCurrentText();
  });
  root.querySelector('#clear-statement').addEventListener('click', () => {
    inputEl.value = '';
    fileEl.value = '';
    analyzeCurrentText();
  });

  function handleFile(file) {
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      inputEl.value = String(reader.result || '');
      analyzeCurrentText();
    };
    reader.readAsText(file);
  }

  fileEl.addEventListener('change', e => handleFile(e.target.files?.[0]));
  dropEl.addEventListener('dragover', e => {
    e.preventDefault();
    dropEl.classList.add('is-dragover');
  });
  dropEl.addEventListener('dragleave', () => dropEl.classList.remove('is-dragover'));
  dropEl.addEventListener('drop', e => {
    e.preventDefault();
    dropEl.classList.remove('is-dragover');
    handleFile(e.dataTransfer?.files?.[0]);
  });

  downloadBtn.addEventListener('click', () => {
    if (!stateRows.length) return;
    const csvLines = [
      ['Date', 'Description', 'Amount_INR', 'Classification', 'Bucket'].map(escapeCsvCell).join(','),
      ...stateRows.map(r => [r.date, r.narration, r.amount.toFixed(2), r.status, r.bucket].map(escapeCsvCell).join(',')),
    ];
    const blob = new Blob([csvLines.join('\n')], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'expencircle-cleaned-statement.csv';
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
    statusEl.textContent = 'Downloaded expencircle-cleaned-statement.csv cleanly from browser memory.';
  });

  inputEl.value = SAMPLE_STATEMENT;
  analyzeCurrentText();
})();
