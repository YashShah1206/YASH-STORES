import { ServiceUnavailableException } from '@nestjs/common';

export function mailConfigured(): boolean {
  return Boolean(process.env.RESEND_API_KEY?.trim() && process.env.MAIL_FROM?.trim());
}

export async function sendPasswordResetOtp(to: string, displayName: string, otp: string) {
  const apiKey = process.env.RESEND_API_KEY?.trim();
  const from = process.env.MAIL_FROM?.trim();
  if (!apiKey || !from) {
    throw new ServiceUnavailableException(
      'Email OTP service is not configured yet. Ask the server admin to add RESEND_API_KEY and MAIL_FROM.',
    );
  }
  const safeName = displayName.replace(/[&<>"']/g, (c) =>
    ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!,
  );
  const html = `
  <div style="font-family:Arial,sans-serif;max-width:480px;margin:0 auto;border:1px solid #dce6ec;border-radius:12px;overflow:hidden">
    <div style="background:linear-gradient(105deg,#091e38,#0d3356 53%,#005d69);padding:20px 24px;color:#fff;border-bottom:3px solid #1fc7b5">
      <h2 style="margin:0;font-size:20px">Kamlesh Stores</h2>
      <div style="font-size:12px;color:#9cf5e6;margin-top:4px">Password Reset Verification</div>
    </div>
    <div style="padding:24px;color:#102c46">
      <p style="margin:0 0 12px">Namaste <strong>${safeName}</strong>,</p>
      <p style="margin:0 0 16px">Use this 6-digit OTP to reset your Kamlesh Stores password. It expires in <strong>10 minutes</strong>.</p>
      <div style="background:#f1f6f8;border:1.5px dashed #005d69;border-radius:8px;padding:14px;text-align:center;font-size:30px;font-weight:800;letter-spacing:8px;color:#091e38">
        ${otp}
      </div>
      <p style="margin:16px 0 0;font-size:12px;color:#52687a">If you did not request this password reset, you can safely ignore this email.</p>
    </div>
  </div>`;

  const response = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${apiKey}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      from,
      to: [to],
      subject: `${otp} — Kamlesh Stores password reset OTP`,
      html,
      text: `Namaste ${displayName}, your Kamlesh Stores password reset OTP is ${otp}. It expires in 10 minutes.`,
    }),
  });
  if (!response.ok) {
    throw new ServiceUnavailableException('Could not send OTP email right now. Try again shortly.');
  }
}
