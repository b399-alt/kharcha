const { escapeHtml } = require('./link_pages');

const FONT = "font-family:Roboto,'Segoe UI',Helvetica,Arial,sans-serif;";

// Mail apps ignore most modern CSS, so this uses tables and inline styles.
// The background is light because many of them recolor dark emails badly.
function buildEmail({ subject, title, intro, button, url, expiry, ignore }) {
  const link = escapeHtml(url);
  const html = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>${escapeHtml(subject)}</title>
</head>
<body style="margin:0;padding:0;background-color:#ffffff;">
  <div style="display:none;max-height:0;overflow:hidden;">${escapeHtml(`${intro} ${expiry}`)}</div>
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" bgcolor="#ffffff">
    <tr><td align="center" style="padding:32px 24px 40px;">
      <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="max-width:440px;">
        <tr><td style="${FONT}font-size:19px;font-weight:700;color:#0a0a0a;padding-bottom:36px;">Kharcha</td></tr>
        <tr><td style="${FONT}font-size:28px;line-height:34px;font-weight:700;color:#0a0a0a;padding-bottom:12px;">${escapeHtml(title)}</td></tr>
        <tr><td style="${FONT}font-size:17px;line-height:26px;color:#3f3f46;padding-bottom:28px;">${escapeHtml(intro)}</td></tr>
        <tr><td style="padding-bottom:16px;">
          <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">
            <tr><td align="center" bgcolor="#35e6a0" style="border-radius:14px;">
              <a href="${link}" style="${FONT}display:block;padding:17px 24px;font-size:17px;line-height:22px;font-weight:700;color:#001a10;text-decoration:none;border-radius:14px;">${escapeHtml(button)}</a>
            </td></tr>
          </table>
        </td></tr>
        <tr><td style="${FONT}font-size:15px;line-height:23px;color:#52525b;padding-bottom:32px;">${escapeHtml(expiry)}</td></tr>
        <tr><td style="${FONT}font-size:14px;line-height:21px;color:#5f5f68;border-top:1px solid #e4e4e7;padding-top:20px;">
          ${escapeHtml(ignore)}<br><br>
          Button not working? Copy this link into your browser:<br>
          <a href="${link}" style="color:#0b6b47;word-break:break-all;">${link}</a>
        </td></tr>
      </table>
    </td></tr>
  </table>
</body>
</html>`;
  const text = [title, intro, `${button}: ${url}`, expiry, ignore, 'Kharcha'].join('\n\n');
  return { subject, html, text };
}

const verificationEmail = (url) => buildEmail({
  subject: 'Verify your Kharcha account',
  title: 'Verify your email',
  intro: 'Confirm this is your email address, then sign in to the Kharcha app.',
  button: 'Verify email',
  url,
  expiry: 'This link works for 24 hours.',
  ignore: 'If you didn’t create a Kharcha account, you can ignore this email.',
});

const passwordResetEmail = (url) => buildEmail({
  subject: 'Reset your Kharcha password',
  title: 'Reset your password',
  intro: 'We received a request to change the password for your Kharcha account.',
  button: 'Choose a new password',
  url,
  expiry: 'This link works once, for one hour.',
  ignore: 'If you didn’t ask for this, you can ignore this email. Your password stays the same.',
});

module.exports = { passwordResetEmail, verificationEmail };
