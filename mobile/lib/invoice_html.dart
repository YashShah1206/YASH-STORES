part of 'invoices.dart';

enum _BillPaper { a4, receipt }

String invoiceHtml(Json invoice, {AppLang lang = AppLang.en}) =>
    _billHtml(invoice, lang, _BillPaper.a4);

String receiptHtml(Json invoice, {AppLang lang = AppLang.en}) =>
    _billHtml(invoice, lang, _BillPaper.receipt);

const _headerGradient = 'linear-gradient(105deg,#091e38,#0d3356 53%,#005d69)';
const _totalColor = '#0b2741';
const _tableColor = '#e7f3f4';

String thermalInvoiceHtml(Json invoice, {AppLang lang = AppLang.en}) {
  final b = BillLanguage(lang);
  final d = invoice['details'] as Json;
  final customer = d['customer'] as Json?;
  final itemLines = rows(d['lines']);
  final payments = rows(invoice['payments']);
  final totalQty = itemLines.fold<int>(0, (s, l) => s + ((l['quantity'] as num?)?.toInt() ?? 0));
  final totalPaise = (invoice['totalPaise'] as int?) ?? 0;
  final duePaise = (invoice['duePaise'] as int?) ?? 0;
  final paidPaise = totalPaise - duePaise;
  final discountPaise = (d['discountPaise'] as int?) ?? 0;
  final isGst = d['tax'] != 'NORMAL';
  final date = localDate(invoice['createdAt']).split('   ');
  final payStatus = b.status(invoice);
  final itemRows = itemLines.asMap().entries.map((e) {
    final l = e.value;
    final unit = _escHtml(b.unit(l['unit']));
    final taxInfo = l['hsn'] == null
        ? ''
        : l['bps'] == null
        ? " · ${b.t('hsn_code')} ${_escHtml(l['hsn'])}"
        : ' · ${_escHtml(_taxLine(l, b))}';
    return '''
        <tr>
          <td class="item">${e.key + 1}. <strong>${_escHtml(b.product(l))}</strong><small>$unit$taxInfo</small></td>
          <td class="r">${_escHtml(l['quantity'])}</td>
          <td class="r">${_billAmount(l['pricePaise'])}</td>
          <td class="r"><strong>${_billAmount(l['amountPaise'])}</strong></td>
        </tr>''';
  }).join();
  const currency = '₹';
  return '''
<!DOCTYPE html>
<html lang="${lang.code}">
<head>
<meta charset="UTF-8"/>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
  @page { size:auto; margin:3mm }
  * { box-sizing:border-box }
  body {margin:0;background:white;color:black;font:11.5px/1.32 Roboto,Arial,sans-serif;
    font-variant-numeric:tabular-nums;overflow-wrap:anywhere}
  html:not([lang=en]) body {font-family:"Noto Sans Gujarati","Noto Sans Devanagari","Nirmala UI",sans-serif;line-height:1.48}
  html:not([lang=en]) body * {letter-spacing:normal}
  .slip {max-width:80mm;padding:3mm;margin:auto}
  .top,.title,.status,.save,.foot {text-align:center}
  h1 {margin:0 0 2px;font:700 24px/1.2 Georgia,serif}
  html:not([lang=en]) h1 {font-family:inherit;line-height:1.35}
  .mark {display:inline-block;width:16px;height:19px;vertical-align:baseline;margin-right:5px}
  .mark path {fill:black;opacity:1}
  .top {font-size:10.5px;padding-bottom:5px}
  .title {border-block:1px dashed black;font-weight:700;font-size:13px;padding:4px 0;letter-spacing:.8px}
  .meta {padding:5px 0;font-size:11px}
  .row {display:flex;justify-content:space-between;gap:5px;align-items:baseline;padding:1px 0}
  .row span:last-child {text-align:right}
  table {width:100%;border-collapse:collapse;text-align:left}
  th {font-size:10.5px;border-block:1px dashed black;padding:4px 0}
  td {padding:3px 0;vertical-align:top}
  td.item {width:43%}
  small {font-size:10px;display:block}
  .r {text-align:right;padding-left:3px}
  .count {border-block:1px dashed black;margin:3px 0;padding:4px 0;font-size:10.5px}
  .net {border-top:1px solid black;border-bottom:3px double black;margin:4px 0;padding:4px 0;font-weight:800;font-size:14px}
  .net span:last-child {font-size:16px}
  .status {border-top:1px dashed black;margin-top:5px;padding-top:5px;font-weight:700}
  .save {font-weight:700;padding-top:3px}
  .foot {border-top:1px dashed black;margin-top:5px;padding:6px 0 2px;font-size:10px}
  .foot strong {font-size:11px}
  tr,.top,.meta,.row,.foot,.settlement {break-inside:avoid}
  .top,.title,thead {break-after:avoid}
  .count {break-before:avoid}
  @media print { .slip {padding:0} }
</style>
</head>
<body>
<div class="slip">
  <div class="top">
    <h1>$_billMark${b.brand}</h1>
    <div>${_escHtml(d['sellerAddress'] ?? b.t('store_type'))}</div>
    ${d['sellerGstin'] != null ? '<div>${b.t('gstin_code')}: ${_escHtml(d['sellerGstin'])}</div>' : ''}
  </div>
  <div class="title">${b.title(d)}</div>
  <div class="meta">
    <div class="row"><span><strong>${b.t('bill_no')} #${_escHtml(invoice['number'])}</strong></span><span>${_escHtml(b.mode(d['mode']))}</span></div>
    <div class="row"><span>${b.t('invoice_date')}: ${_escHtml(date.first)}</span><span>${_escHtml(date.last)}</span></div>
    <div>${b.t('cashier')}: ${_escHtml(d['cashier'])}</div>
    <div>${b.t('customer')}: ${_escHtml(customer?['name'] ?? b.t('walk_in'))}${customer?['phone'] != null ? ' (${_escHtml(customer!['phone'])})' : ''}</div>
    ${customer?['address'] != null ? '<div>${_escHtml(customer!['address'])}</div>' : ''}
    ${customer?['gstin'] != null ? '<div>${b.t('buyer_gstin')}: ${_escHtml(customer!['gstin'])}</div>' : ''}
  </div>
  <table>
    <thead>
      <tr>
        <th>${b.t('col_item')}</th>
        <th class="r">${b.t('col_qty')}</th>
        <th class="r">${b.t('col_rate')}</th>
        <th class="r">${b.t('col_amt')}</th>
      </tr>
    </thead>
    <tbody>$itemRows</tbody>
  </table>
  <div class="row count"><span>${b.t('total_items')}: ${itemLines.length}</span><span>${b.t('total_qty')}: $totalQty</span></div>
  <div class="row"><span>${b.t('subtotal')}</span><span>$currency${_billAmount(d['subtotalPaise'])}</span></div>
  ${discountPaise > 0 ? '<div class="row"><span>${b.t('discount')}</span><span>-$currency${_billAmount(discountPaise)}</span></div>' : ''}
  ${isGst ? '<div class="row"><span>${b.t('taxable')}</span><span>$currency${_billAmount(d['taxablePaise'])}</span></div>' : ''}
  ${d['tax'] == 'LOCAL' ? '<div class="row"><span>${b.t('cgst_label')}</span><span>$currency${_billAmount(d['cgstPaise'])}</span></div><div class="row"><span>${b.t('sgst_label')}</span><span>$currency${_billAmount(d['sgstPaise'])}</span></div>' : ''}
  ${d['tax'] == 'INTERSTATE' ? '<div class="row"><span>${b.t('igst_label')}</span><span>$currency${_billAmount(d['igstPaise'])}</span></div>' : ''}
  <div class="settlement">
  <div class="row net"><span>${b.t('net_payable')}</span><span>$currency${_billAmount(totalPaise)}</span></div>
  ${payments.map((p) => '<div class="row" style="font-size:10.5px"><span>${b.t('amount_paid')} (${_escHtml(b.payment(p['method']))})</span><span>$currency${_billAmount(p['amountPaise'])}</span></div>').join()}
  <div class="row"><span><strong>${b.t('amount_paid')}</strong></span><span><strong>$currency${_billAmount(paidPaise)}</strong></span></div>
  <div class="row"><span><strong>${b.t('balance_due')}</strong></span><span><strong>$currency${_billAmount(duePaise)}</strong></span></div>
  <div class="status">${b.t('status_prefix')}: $payStatus</div>
  ${discountPaise > 0 ? '<div class="save">${b.t('savings')} · $currency${_billAmount(discountPaise)}</div>' : ''}
  </div>
  <div class="foot"><strong>${b.t('thank_you')}</strong><br/>${b.t('policy')}</div>
</div>
</body>
</html>
''';
}

const _billMark =
    '<svg viewBox="18 12 54 60" class="mark" xmlns="http://www.w3.org/2000/svg"><path fill="currentColor" d="M19 19L32 13L32 65L19 71Z"/><path fill="currentColor" d="M36 33L54 14L70 14L42 44L36 50Z"/><path fill="currentColor" opacity=".85" d="M45 45L71 71L53 71L36 53Z"/><path fill="#54f1cd" d="M55 42L63 34L71 42L63 50Z"/></svg>';

String _escHtml(Object? raw) => (raw ?? '')
    .toString()
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

final _billWaves =
    '<svg class="waves" viewBox="0 0 758 155" preserveAspectRatio="none" '
    'fill="none" stroke="#77f9e6" stroke-opacity=".18" stroke-width=".85">'
    '${List.generate(28, (i) => '<path d="M${130 + 7 * i} 190 C${442 + i * 6} ${120 + 6 * i} ${489 - i * 2} ${38 - 6 * i} ${563 + i * 8} -32"/>').join()}</svg>';

String _billHtml(Json invoice, AppLang lang, _BillPaper paper) {
  final b = BillLanguage(lang);
  final d = invoice['details'] as Json;
  final customer = d['customer'] as Json?;
  final items = rows(d['lines']);
  final payments = rows(invoice['payments']);
  final totalQty = items.fold<int>(0, (s, l) => s + (l['quantity'] as num).toInt());
  final total = invoice['totalPaise'] as int;
  final due = invoice['duePaise'] as int;
  final discount = (d['discountPaise'] as int?) ?? 0;
  final gst = d['tax'] != 'NORMAL';
  final wide = paper == _BillPaper.a4;
  final nonce = wide ? const Uuid().v4() : '';
  final hasHsn = wide && items.any((line) => line['hsn'] != null);
  final status = invoice['status'] == 'CANCELLED'
      ? 'cancelled'
      : due > 0
      ? 'due'
      : 'paid';
  final date = localDate(invoice['createdAt']);
  final methods = payments.isEmpty
      ? b.payment('CREDIT')
      : payments.map((p) => b.payment(p['method'])).toSet().join(' / ');

  String pair(String label, Object? value, [String style = '']) =>
      '<div class="pair $style"><span>${_escHtml(label)}</span><b>${_escHtml(value)}</b></div>';
  String amount(String label, int paise, [String style = '']) =>
      pair(b.t(label), '${paise < 0 ? '−' : ''}₹${_billAmount(paise.abs())}', style);

  final itemRows = items.asMap().entries.map((entry) {
    final line = entry.value;
    final qty = _escHtml(line['quantity']);
    final price = _billAmount(line['pricePaise']);
    final sum = _billAmount(line['amountPaise']);
    final unit = _escHtml(b.unit(line['unit']));
    final taxInfo = line['hsn'] == null
        ? ''
        : wide
        ? " · ${b.t('gst_code')} ${rupees(line['bps'])}%"
        : ' · ${_escHtml(_taxLine(line, b))}';
    return '''
      <tr>
        ${wide ? '<td class="index">${entry.key + 1}</td>' : ''}
        <td class="product"><strong>${_escHtml(b.product(line))}</strong>
          <small>${wide ? '1 $unit · ₹$price × $qty = ₹$sum' : unit}$taxInfo</small></td>
        ${hasHsn ? '<td class="code">${_escHtml(line['hsn'] ?? '–')}</td>' : ''}
        <td>$qty</td><td>₹$price</td><td><strong>₹$sum</strong></td>
      </tr>''';
  }).join();

  final taxTable = !wide || !gst
      ? ''
      : '''
    <section class="tax">
      <h3>${b.t('tax_split')}</h3>
      <table><thead><tr>
        <th>${b.t('tax_summary')}</th><th>${b.t('taxable')}</th>
        <th>${b.t('cgst_label')}</th><th>${b.t('sgst_label')}</th>
        <th>${b.t('igst_label')}</th><th>${b.t('total_tax')}</th>
      </tr></thead><tbody><tr>
        <td>${b.t(d['tax'] == 'LOCAL' ? 'tax_local' : 'tax_interstate')}</td>
        ${['taxablePaise', 'cgstPaise', 'sgstPaise', 'igstPaise', 'taxPaise'].map((key) => '<td>₹${_billAmount(d[key] ?? 0)}</td>').join()}
      </tr></tbody></table>
    </section>''';

  final receipts = payments.isEmpty
      ? '<small>${b.t('no_payment')}</small>'
      : payments.map((p) {
          final method = b.payment(p['method']);
          final day = localDate(p['createdAt']).split('   ').first;
          return pair('$method · $day', '₹${_billAmount(p['amountPaise'])}');
        }).join();

  return '''
<!DOCTYPE html>
<html lang="${lang.code}">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
${wide ? _a4Head(nonce) : ''}
<style>
  @page { ${wide ? 'size:A4;margin:0' : 'size:auto;margin:3mm'} }
  $_billStyles
  ${wide ? _a4Styles : ''}
</style>
</head>
<body>
<article class="${paper.name} $status">
  <header>
    $_billWaves
    $_billMark
    <div class="store">
      <h1>${b.brand}</h1>
      <div class="subtitle">${_escHtml(d['sellerAddress'] ?? b.t('store_type'))}</div>
      ${d['sellerGstin'] == null ? '' : '<div>${b.t('gstin_code')} &nbsp;${_escHtml(d['sellerGstin'])}</div>'}
    </div>
    <div class="identity">
      <div class="title">${b.title(d)}</div>
      <div class="number">#${_escHtml(invoice['number'])}</div>
      <div>${_escHtml(b.mode(d['mode']))}</div>
    </div>
  </header>
  <section class="meta">
    <div class="buyer">
      <h3>${b.t('customer')}</h3>
      <h2>${_escHtml(customer?['name'] ?? b.t('walk_in'))}</h2>
      ${customer?['address'] == null ? '' : '<div>${_escHtml(customer!['address'])}</div>'}
      ${customer?['phone'] == null ? '' : '<div>${_escHtml(customer!['phone'])}</div>'}
      ${customer?['gstin'] == null ? '' : '<div>${b.t('buyer_gstin')} &nbsp;${_escHtml(customer!['gstin'])}</div>'}
    </div>
    <div class="facts">
      ${pair(b.t('invoice_date'), date.replaceAll('   ', ' · '))}
      ${pair(b.t('cashier'), d['cashier'])}
      ${pair(b.t('payment_method'), methods)}
    </div>
  </section>
  <section class="ledger">
    <table class="items">
      <thead><tr>
        ${wide ? '<th class="index">${b.t('serial')}</th>' : ''}
        <th class="product">${b.t('col_item')}</th>
        ${hasHsn ? '<th class="code">${b.t('hsn_code')}</th>' : ''}
        <th>${b.t('col_qty')}</th><th>${b.t('col_rate')}</th><th>${b.t('col_amt')}</th>
      </tr></thead>
      <tbody>$itemRows</tbody>
    </table>
  </section>
  <div class="closing">
    <section class="count">
      <span>${b.t('total_items')} &nbsp;<b>${items.length}</b></span>
      <span>${b.t('total_qty')} &nbsp;<b>$totalQty</b></span>
    </section>
  <section class="summary">
    <div class="payments">
      <h3>${b.t('payment_receipts')}</h3>
      $receipts
      ${discount > 0 ? amount('savings', discount, 'saving') : ''}
    </div>
    <div class="totals">
      ${amount('subtotal', d['subtotalPaise'])}
      ${discount > 0 ? amount('discount', -discount, 'discount') : ''}
      ${gst ? amount('taxable', d['taxablePaise']) : ''}
      ${d['tax'] == 'LOCAL' ? amount('cgst_label', d['cgstPaise']) + amount('sgst_label', d['sgstPaise']) : ''}
      ${d['tax'] == 'INTERSTATE' ? amount('igst_label', d['igstPaise']) : ''}
      ${amount(wide ? 'invoice_total' : 'net_payable', total, 'total')}
      ${amount('amount_paid', total - due)}
      ${amount('balance_due', due, 'balance')}
      <div class="status">${b.status(invoice)}</div>
    </div>
  </section>
  $taxTable
  </div>
  <footer>
    <div class="sign">$_billMark<div><strong>${b.t('thank_you')}</strong>
      <small>${b.t('policy')}</small></div></div>
    ${wide ? '''
    <div class="terms">
      <span>${b.t('terms')}</span>
      <b>${b.t('invoice')} #${_escHtml(invoice['number'])} &nbsp;·&nbsp;
        ${b.t('invoice_page')} <span class="page-number">1 / 1</span></b>
    </div>''' : ''}
  </footer>
</article>
${wide ? '<template id="continued">${b.t('invoice_continued')}</template>' : ''}
</body>
</html>''';
}

const _billStyles =
    '''
  *{box-sizing:border-box;-webkit-print-color-adjust:exact;print-color-adjust:exact}
  body{margin:0;background:white;color:#102c46;font:14px/1.45 Roboto,"Segoe UI",sans-serif;
    font-variant-numeric:tabular-nums;overflow-wrap:anywhere}
  html:not([lang=en]) body{font-family:"Noto Sans Gujarati","Noto Sans Devanagari","Nirmala UI",sans-serif;line-height:1.55}
  html:not([lang=en]) body *{letter-spacing:normal;text-transform:none}
  article{--pad:32px;--tone:#006958;--tint:#e3f7f0;border:1px solid #dce6ec;border-bottom:4px solid #098687}
  .due{--tone:#934114;--tint:#fff1e6}
  .cancelled{--tone:#a52739;--tint:#fff0f1}
  header{position:relative;display:flex;align-items:center;padding:28px var(--pad);min-height:144px;
    color:white;background:$_headerGradient;border-bottom:4px solid #1fc7b5}
  .waves{position:absolute;left:0;top:0;width:100%;height:100%}
  .mark{width:48px;height:54px;flex:none;margin-right:16px}
  header>*{position:relative}
  .store{flex:1;font-size:13px;color:#c9e8f1}
  h1,h2,h3{margin:0}
  h1{font-size:31px;letter-spacing:-.75px;color:white;line-height:1.3}
  .subtitle{margin-top:4px}
  .identity{text-align:right;margin-left:12px;max-width:38%;font-size:13px;color:#c9e8f1}
  .title,h3{font-weight:700;font-size:12px;letter-spacing:1.4px;text-transform:uppercase;color:#087571}
  .title{color:#9cf5e6}
  .number{font-size:28px;line-height:1.35;font-weight:700;color:white}
  section,footer{padding:0 var(--pad)}
  .meta,.summary{display:flex;justify-content:space-between;padding-top:26px;padding-bottom:26px}
  .meta{color:#52687a;align-items:center}
  .buyer,.payments{width:46%}
  .facts,.totals{width:48%}
  h2{font-size:20px;margin:4px 0;color:#102c46}
  .facts{padding-left:22px;border-left:1px solid #dce6ec}
  .pair,.terms{display:flex;align-items:baseline;justify-content:space-between;padding:5px 0}
  .pair b,.terms b{text-align:right;margin-left:8px;color:#102c46}
  .facts b{font-weight:500}
  table{width:100%;border-spacing:0;text-align:right}
  th{background:$_tableColor;color:#15565e;letter-spacing:.8px;text-transform:uppercase;font-size:12px}
  th:first-child{border-left:3px solid #0b9c94}
  td,th{padding:11px 10px;border-bottom:1px solid #dce6ec}
  td{font-size:15px}
  .items tr:nth-child(even){background:#f7fafc}
  .product,.tax tr>:first-child{text-align:left}
  .product{width:45%}
  .index,.code{text-align:center;font-size:12px}
  td.index{color:#536b80}
  small{display:block;font-size:12.5px;color:#536b80;margin-top:3px}
  .count{padding-top:13px;font-size:13px;color:#52687a}
  .count span+span{padding-left:18px;margin-left:18px;border-left:1px solid #cddde4}
  .payments h3{margin:4px 0 8px}
  .payments .pair{font-size:13px;border-bottom:1px solid #e1e9ee;padding:9px 0}
  .totals .pair{padding:5px 14px}
  .pair.discount,.pair.saving,.discount b,.saving b{color:#04766b}
  .pair.total{background:$_totalColor;border-left:4px solid #14c2ae;color:white;align-items:center;
    font-weight:700;margin:10px 0;padding:11px 14px;border-radius:6px}
  .total b{font-size:22px;color:inherit}
  .pair.balance{border-top:1px solid #dce6ec;padding-top:10px;margin-top:4px;font-weight:700}
  .balance b,.status{color:var(--tone)}
  .status{background:var(--tint);margin-top:9px;padding:8px 5px;text-align:center;border-radius:5px;
    font-size:13px;letter-spacing:.7px;font-weight:700}
  .tax{padding-bottom:24px}
  .tax h3{margin-bottom:10px}
  .tax td{font-size:13px}
  .sign{display:flex;align-items:center;border-top:1px solid #dce6ec;padding:21px 0}
  .sign .mark{width:30px;height:34px;color:#0b405b}
  .terms{background:#f1f6f8;font-size:12px;color:#52687a;margin:0 calc(-1 * var(--pad));padding:11px var(--pad)}
  header,tr,.meta,.totals,.pair,.tax,.count,footer{break-inside:avoid}
  thead,h3{break-after:avoid}
  .count{break-before:avoid}
  .receipt{--pad:15px;font-size:12px}
  article:not(.a4) header{min-height:98px;padding:18px var(--pad)}
  article:not(.a4) .mark{width:29px;height:34px;margin-right:9px}
  article:not(.a4) h1{font-size:20px;letter-spacing:-.5px}
  article:not(.a4) .store,article:not(.a4) .identity{font-size:10.5px}
  article:not(.a4) .title{font-size:9px;letter-spacing:.5px}
  article:not(.a4) .number{font-size:19px}
  article:not(.a4) .meta,article:not(.a4) .summary{display:block;padding-top:14px;padding-bottom:14px}
  article:not(.a4) section>div{width:100%}
  article:not(.a4) .facts{padding:9px 0 0;border:0;border-top:1px solid #dce6ec;margin-top:10px}
  article:not(.a4) h2{font-size:16px}
  article:not(.a4) h3,article:not(.a4) .status{font-size:11px}
  article:not(.a4) .pair{font-size:1em;padding:3px 0}
  article:not(.a4) td,article:not(.a4) th{font-size:1em;padding:8px 3px}
  article:not(.a4) th{font-size:.86em;letter-spacing:.3px}
  article:not(.a4) .product{width:39%;padding-left:5px}
  article:not(.a4) small{font-size:.9em}
  article:not(.a4) .count{padding-top:9px;font-size:.95em}
  article:not(.a4) .payments{margin-bottom:12px}
  article:not(.a4) .pair.total{padding:9px}
  article:not(.a4) .total b{font-size:1.38em}
  article:not(.a4) .sign{display:block;text-align:center;padding:14px 0}
  article:not(.a4) .sign .mark{display:none}
  @media (max-width:340px){
    article:not(.a4){--pad:7px;font-size:10.5px}
    article:not(.a4) h1{font-size:16px}
    article:not(.a4) .mark{width:23px;margin-right:6px}
    article:not(.a4) .identity{margin-left:5px}
  }
  @media print{
    article:not(.a4){--pad:2px;border:0;font-size:10.5px}
    article:not(.a4) header{padding:12px 5px;min-height:0}
    article:not(.a4) .pair.total{padding:7px}
  }
''';
