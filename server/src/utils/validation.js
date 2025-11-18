// Password validation: min 8 chars, 1 uppercase, 1 lowercase, 1 digit, 1 special char
const validatePassword = (password) => {
  const minLength = password.length >= 8;
  const hasUppercase = /[A-Z]/.test(password);
  const hasLowercase = /[a-z]/.test(password);
  const hasDigit = /\d/.test(password);
  const hasSpecial = /[!@#$%^&*(),.?":{}|<>]/.test(password);

  return {
    valid: minLength && hasUppercase && hasLowercase && hasDigit && hasSpecial,
    errors: {
      minLength: !minLength ? 'Password must be at least 8 characters' : null,
      hasUppercase: !hasUppercase ? 'Password must contain at least one uppercase letter' : null,
      hasLowercase: !hasLowercase ? 'Password must contain at least one lowercase letter' : null,
      hasDigit: !hasDigit ? 'Password must contain at least one digit' : null,
      hasSpecial: !hasSpecial ? 'Password must contain at least one special character' : null
    }
  };
};

const validateEmail = (email) => {
  const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
  return emailRegex.test(email);
};

module.exports = { validatePassword, validateEmail };
