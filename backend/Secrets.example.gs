// Copy this file to Secrets.gs and replace with your own 64-char hex key.
// Generate one with: node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
const SECRETS = Object.freeze({
  APP_KEY: 'REPLACE_WITH_64_HEX_CHARACTER_RANDOM_KEY',
});
