/**
 * Configuration and feature flag for OTP Password Recovery.
 * OTP recovery requires Custom SMTP, customized email templates, and Supabase Auth OTP policies.
 * Keep disabled by default until the project owner finishes configuring SMTP and template in Supabase.
 */
export function isOtpRecoveryEnabled(env = typeof import.meta !== 'undefined' && import.meta.env ? import.meta.env : process.env) {
    if (!env) return false;
    const flag = env.VITE_AUTH_OTP_ENABLED;
    return flag === 'true' || flag === true || flag === '1';
}

export const OTP_CONFIG = {
    codeLength: 8,
    expiryMinutes: 10,
    resendCooldownSeconds: 60,
};
