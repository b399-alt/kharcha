// The web pages people land on from links in Kharcha's emails. Styles are
// inline and there are no scripts, so they work under the API's strict CSP.

const RING = 339.3; // circumference of the r=54 ring below

const MARKS = {
  success: { color: '#35e6a0', path: 'M46 71l16 16 32-34' },
  problem: { color: '#ffb547', path: 'M70 46v28M70 90v.5' },
};

const STYLES = `
  :root { color-scheme: dark; }
  * { box-sizing: border-box; }
  body {
    margin: 0; min-height: 100vh; min-height: 100dvh;
    display: flex; flex-direction: column;
    padding: 28px 24px 32px;
    background: #000; color: #fff;
    font: 400 17px/1.55 Inter, Roboto, system-ui, -apple-system, "Segoe UI", sans-serif;
    -webkit-font-smoothing: antialiased;
  }
  .brand { width: 100%; max-width: 400px; margin: 0 auto; font-weight: 700; font-size: 19px; letter-spacing: -.01em; }
  main {
    flex: 1; width: 100%; max-width: 400px; margin: 0 auto;
    display: flex; flex-direction: column; justify-content: center;
    padding: 32px 0 56px;
  }
  .mark { width: 132px; height: 132px; margin: 0 0 32px -6px; display: block; }
  .mark circle, .mark path { fill: none; stroke-linecap: round; stroke-linejoin: round; }
  .track { stroke: #191919; stroke-width: 14; }
  .ring {
    stroke-width: 14; stroke-dasharray: ${RING};
    transform: rotate(-90deg); transform-origin: 70px 70px;
    animation: draw .9s cubic-bezier(.2, .7, .2, 1) both;
  }
  .glyph { stroke-width: 9; animation: appear .3s .55s ease-out both; }
  @keyframes draw { from { stroke-dashoffset: ${RING}; } to { stroke-dashoffset: 0; } }
  @keyframes appear { from { opacity: 0; } to { opacity: 1; } }
  h1 {
    margin: 0 0 12px; font-size: 32px; line-height: 1.15; font-weight: 700;
    letter-spacing: -.025em; text-wrap: balance;
  }
  p { margin: 0; color: #a1a1aa; text-wrap: pretty; }
  p + p { margin-top: 12px; }
  form { margin-top: 28px; }
  label { display: block; margin-bottom: 8px; font-weight: 600; font-size: 15px; }
  input[type=password] {
    width: 100%; height: 56px; padding: 0 16px;
    background: #111; color: #fff; border: 1px solid #3a3a3a; border-radius: 14px;
    font: inherit;
  }
  .hint { margin-top: 8px; font-size: 15px; }
  .error { margin: 0 0 16px; color: #ff8b94; }
  button {
    width: 100%; height: 56px; margin-top: 24px;
    background: #35e6a0; color: #001a10; border: 0; border-radius: 14px;
    font: inherit; font-weight: 700; cursor: pointer;
  }
  button:hover { background: #5cedb4; }
  button:active { background: #2bcb8c; }
  :focus-visible { outline: 3px solid #35e6a0; outline-offset: 3px; }
  @media (prefers-reduced-motion: reduce) { .ring, .glyph { animation: none; } }
`;

function escapeHtml(value) {
  return String(value)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
}

function layout(title, content) {
  return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <meta name="theme-color" content="#000000">
  <meta name="robots" content="noindex">
  <title>${escapeHtml(title)} · Kharcha</title>
  <style>${STYLES}</style>
</head>
<body>
  <div class="brand">Kharcha</div>
  <main>
${content}
  </main>
</body>
</html>`;
}

// A result: a mark, what happened, and what to do next.
function messagePage({ kind, title, paragraphs }) {
  const { color, path } = MARKS[kind];
  return layout(title, `    <svg class="mark" viewBox="0 0 140 140" aria-hidden="true">
      <circle class="track" cx="70" cy="70" r="54"/>
      <circle class="ring" cx="70" cy="70" r="54" stroke="${color}"/>
      <path class="glyph" d="${path}" stroke="${color}"/>
    </svg>
    <h1>${escapeHtml(title)}</h1>
${paragraphs.map((text) => `    <p>${escapeHtml(text)}</p>`).join('\n')}`);
}

const emailVerifiedPage = () => messagePage({
  kind: 'success',
  title: 'Your email is verified',
  paragraphs: ['Go back to the Kharcha app and sign in.'],
});

const verificationProblemPage = () => messagePage({
  kind: 'problem',
  title: 'This link no longer works',
  paragraphs: [
    'You may already be verified. Go back to the Kharcha app and try signing in.',
    'If it still asks you to verify, tap Resend there and open the newest email. Links last 24 hours.',
  ],
});

const resetProblemPage = () => messagePage({
  kind: 'problem',
  title: 'This link no longer works',
  paragraphs: [
    'Reset links work once and last for one hour.',
    'Go back to the Kharcha app, tap Forgot?, and open the newest email.',
  ],
});

const passwordUpdatedPage = () => messagePage({
  kind: 'success',
  title: 'Your password is changed',
  paragraphs: [
    'Go back to the Kharcha app and sign in with your new password. Every device was signed out.',
  ],
});

function resetPasswordPage({ token, error }) {
  return layout('Choose a new password', `    <h1>Choose a new password</h1>
    <p>You’ll use it to sign in to Kharcha.</p>
    <form method="post" action="/api/auth/reset-password">
      ${error ? `<p class="error" id="error" role="alert">${escapeHtml(error)}</p>` : ''}
      <input type="hidden" name="token" value="${escapeHtml(token)}">
      <label for="new-password">New password</label>
      <input id="new-password" type="password" name="newPassword" minlength="12"
        autocomplete="new-password" aria-describedby="${error ? 'error ' : ''}hint" required>
      <p class="hint" id="hint">At least 12 characters.</p>
      <button type="submit">Change password</button>
    </form>`);
}

module.exports = {
  emailVerifiedPage,
  escapeHtml,
  passwordUpdatedPage,
  resetPasswordPage,
  resetProblemPage,
  verificationProblemPage,
};
