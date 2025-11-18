const nodemailer = require('nodemailer');

const isEmailConfigured =
  process.env.SMTP_HOST &&
  process.env.SMTP_PORT &&
  process.env.SMTP_USER &&
  process.env.SMTP_PASS;

let transporter = null;

if (isEmailConfigured) {
  const port = Number(process.env.SMTP_PORT) || 587;
  transporter = nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port,
    secure: port === 465,
    auth: {
      user: process.env.SMTP_USER,
      pass: process.env.SMTP_PASS
    }
  });
} else {
  console.warn(
    '⚠️  SMTP environment variables are not fully configured. Email tokens will be logged to the console instead of sending real emails.'
  );
}

const buildUrl = (path, token) => {
  const baseUrl = process.env.APP_BASE_URL || 'http://localhost:3000';
  const separator = path.includes('?') ? '&' : '?';
  return `${baseUrl}${path}${separator}token=${token}`;
};

const sendVerificationEmail = async (email, token) => {
  const verificationUrl = buildUrl('/api/auth/verify-email', token);

  if (!transporter) {
    console.log('📧 Verification token (email not sent):', token);
    console.log('🔗 Verification URL:', verificationUrl);
    return;
  }
  
  try {
    await transporter.sendMail({
      from: process.env.EMAIL_FROM,
      to: email,
      subject: 'Verify your email',
      html: `
        <h1>Email Verification</h1>
        <p>Click the link below to verify your email:</p>
        <a href="${verificationUrl}">${verificationUrl}</a>
        <p>This link will expire in 24 hours.</p>
      `
    });
    console.log('✅ Verification email sent to:', email);
    if (process.env.NODE_ENV !== 'production') {
      console.log('🔗 Verification URL (dev):', verificationUrl);
    }
  } catch (error) {
    console.error('❌ Email sending failed:', error.message);
    console.log('📧 Verification token:', token);
    console.log('🔗 Verification URL:', verificationUrl);
  }
};

const sendPasswordResetEmail = async (email, token) => {
  const resetUrl = buildUrl('/api/auth/reset-password', token);

  if (!transporter) {
    console.log('📧 Password reset token (email not sent):', token);
    console.log('🔗 Password reset URL:', resetUrl);
    return;
  }
  
  try {
    await transporter.sendMail({
      from: process.env.EMAIL_FROM,
      to: email,
      subject: 'Password Reset Request',
      html: `
        <h1>Password Reset</h1>
        <p>Click the link below to reset your password:</p>
        <a href="${resetUrl}">${resetUrl}</a>
        <p>This link will expire in 1 hour.</p>
        <p>If you didn't request this, please ignore this email.</p>
      `
    });
    console.log('✅ Password reset email sent to:', email);
    if (process.env.NODE_ENV !== 'production') {
      console.log('🔗 Password Reset URL (dev):', resetUrl);
    }
  } catch (error) {
    console.error('❌ Email sending failed:', error.message);
    console.log('📧 Reset token:', token);
    console.log('🔗 Password reset URL:', resetUrl);
  }
};

module.exports = { sendVerificationEmail, sendPasswordResetEmail };
