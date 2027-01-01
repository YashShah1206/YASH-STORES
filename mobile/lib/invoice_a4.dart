part of 'invoices.dart';

// Measurements are in CSS pixels at 96 dpi. Leave a small rounding allowance
// inside the physical paper edges for Chromium's print layout.
const _a4Styles = '''
  body{max-width:794px;margin:0 auto}
  article.a4{height:1120px;display:flex;flex-direction:column;break-inside:avoid;
    border-bottom-width:4px;--pad:34px}
  article.a4+article.a4{break-before:page}
  .a4>*{flex:none}
  .a4 .ledger{flex:1 0 auto;display:flex;flex-direction:column}
  .a4 .ledger>*{flex:none}
  .a4 .ledger::after{content:"";flex:1 0 0;
    background:repeating-linear-gradient(0deg,transparent 0,transparent 55px,#edf2f5 55px,#edf2f5 56px)}
  .a4 .items{table-layout:fixed}
  .a4 .items .index{width:7%}
  .a4 .items .code{width:12%}
  .a4 .items .product{width:auto}
  .a4 .items th:nth-last-child(3){width:10%}
  .a4 .items th:nth-last-child(2){width:17%}
  .a4 .items th:last-child{width:19%}
  .a4 .count{margin:0 var(--pad);border-block:1px solid #dce6ec;
    padding:10px 12px;background:#f7fafc}
  .a4 .count b{color:#102c46}
  .a4 .terms b{white-space:nowrap}
  .a4 .terms span:first-child{font-size:11px}
  .a4 .terms .page-number{font-size:12px}
  .a4 .next{text-align:right;font-size:12px;font-weight:600;color:#087571;
    margin:0 var(--pad);padding:12px 0;border-top:1px solid #dce6ec}
  .a4.dense .items td,.a4.dense .items th{padding:6px 7px}
  .a4.dense .items td{font-size:13px}
  .a4.dense .items small{font-size:11px;margin-top:1px}
  .a4.dense .meta,.a4.dense .summary{padding-block:16px}
  .a4.dense .pair{padding-block:3px}
  .a4.dense .pair.total{padding-block:9px}
  .a4.dense .sign{padding-block:14px}
  .a4.dense .tax{padding-bottom:14px}
  .a4.dense .tax th,.a4.dense .tax td{padding:7px}
  .a4.dense .payments .pair{padding-block:5px}
  .a4.following .buyer>:not(h2),.a4.following .facts>.pair:not(:first-child){display:none}
  .a4.following .meta h2{font-size:15px}
  .a4.following .meta{padding-block:12px}
  .a4 .payment-list{padding:10px 0}
  .a4 .payment-list .pair{border-bottom:1px solid #dce6ec;padding:7px 0}
  @media print {
    article.a4{width:100%}
  }
''';

// The script is fixed application code. Product and customer values are escaped
// text nodes in the document and never interpolated into the script.
String _a4Head(String nonce) =>
    '''
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-$nonce'; base-uri 'none'">
<script nonce="$nonce">$_paginateA4</script>
''';

const _paginateA4 = r'''
document.addEventListener('DOMContentLoaded', () => {
  const first = document.querySelector('article.a4');
  const closing = first.querySelector('.closing');
  const rows = Array.from(first.querySelectorAll('.items tbody tr'));
  const fits = sheet => sheet.scrollHeight <= sheet.clientHeight;
  const sheets = [first];

  // Use normal spacing on short bills. On busy pages reduce padding first,
  // then let the browser measure actual wrapped rows in the selected script.
  if (!fits(first)) first.classList.add('dense');
  if (!fits(first)) {
    closing.remove();
    first.querySelector('tbody').replaceChildren();
    const next = document.createElement('div');
    next.className = 'next';
    next.textContent = document.getElementById('continued').content.textContent;
    first.querySelector('footer').before(next);
    const template = first.cloneNode(true);
    template.classList.add('following');

    function addSheet() {
      const copy = template.cloneNode(true);
      sheets[sheets.length - 1].after(copy);
      sheets.push(copy);
      return copy;
    }

    let sheet = first;
    for (const row of rows) {
      const body = sheet.querySelector('tbody');
      body.append(row);
      if (!fits(sheet)) {
        sheet = addSheet();
        sheet.querySelector('tbody').append(row);
      }
    }

    function closeSheet(page) {
      const notice = page.querySelector('.next');
      notice.style.display = 'none';
      notice.before(closing);
    }
    closeSheet(sheet);
    if (!fits(sheet)) {
      const previous = sheet;
      previous.querySelector('.next').style.display = 'block';
      sheet = addSheet();
      closeSheet(sheet);
      sheet.querySelector('.items').hidden = true;

      // Give the last sheet real items instead of isolating the totals.
      const source = previous.querySelector('tbody');
      const destination = sheet.querySelector('tbody');
      const target = Math.floor(source.rows.length / 2);
      while (destination.rows.length < target) {
        sheet.querySelector('.items').hidden = false;
        const row = source.lastElementChild;
        destination.prepend(row);
        if (!fits(sheet)) {
          source.append(row);
          sheet.querySelector('.items').hidden = destination.rows.length === 0;
          break;
        }
      }
    }

    // A long instalment history can exceed a whole sheet by itself.
    // Flow payment records onto their own pages, keeping the totals together.
    if (!fits(sheet)) {
      const payments = closing.querySelector('.payments');
      const records = Array.from(payments.querySelectorAll('.pair:not(.saving)'));
      records.forEach(row => row.remove());
      const heading = payments.querySelector('h3');
      const last = sheets.pop();
      let list;
      function paymentSheet() {
        const page = addSheet();
        page.querySelector('.items').remove();
        list = document.createElement('div');
        list.className = 'payment-list';
        list.append(heading.cloneNode(true));
        page.querySelector('.ledger').append(list);
        return page;
      }
      // Keep some entries alongside the total, in chronological order.
      while (records.length) {
        const record = records.pop();
        heading.after(record);
        if (!fits(last)) {
          record.remove();
          records.push(record);
          break;
        }
      }
      let paymentPage;
      for (const record of records) {
        if (!paymentPage) paymentPage = paymentSheet();
        list.append(record);
        if (!fits(paymentPage)) {
          paymentPage = paymentSheet();
          list.append(record);
        }
      }
      sheets.push(last);
    }
  }

  sheets.forEach((sheet, i) => {
    const body = sheet.querySelector('.items tbody');
    if (body && !body.rows.length) body.closest('table').remove();
    sheet.querySelector('.page-number').textContent = (i + 1) + ' / ' + sheets.length;
  });
  if (sheets.every(fits) && document.querySelectorAll('.items tbody tr').length === rows.length) {
    document.body.dataset.pages = String(sheets.length);
  }
});
''';
