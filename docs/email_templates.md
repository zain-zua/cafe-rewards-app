# Sign-in emails (Firebase Authentication templates)

The app sends two emails through Firebase, not from our own code:

| Email | When | What we can change |
|-------|------|--------------------|
| Email address verification | After sign-up with email/password, and "Resend link" | Sender name, reply-to, subject (Firebase locks the message to stop spam) |
| Password reset | "Forgot password?" on the sign-in screen | Sender name, reply-to, subject **and** message |

Set them up once per Firebase project: dev, prod, and each café's own project.

## 1. App name (used inside both emails)

Firebase console → Project settings → General → **Public-facing name**: the
café's name as customers know it, e.g. `Demo Café`. The emails show it
wherever they say `%APP_NAME%`.

## 2. Each template

Firebase console → Authentication → **Templates** → pencil icon on the template.

For both templates:

- **Sender name:** the café's name, e.g. `Demo Café`.
- **Reply to:** the café's contact email (for example the one in `CafeLegal`
  in its `CafeConfig`), so replies reach the café, not a no-reply address.
- **Template language:** English.

### Email address verification

**Subject:**

```
Confirm your email for %APP_NAME%
```

The message itself can't be edited. Firebase's own text is short and links
to the confirmation page.

### Password reset

**Subject:**

```
Reset your %APP_NAME% password
```

**Message** (the box accepts simple HTML):

```html
<p>Hello,</p>
<p>We got a request to reset the password for %EMAIL% in the %APP_NAME% app.</p>
<p><a href="%LINK%">Choose a new password</a></p>
<p>Your stamps and free drinks are safe: changing your password doesn't affect them.</p>
<p>If you didn't ask for this, you can ignore this email and your password stays the same.</p>
<p>Thanks,<br>%APP_NAME%</p>
```

`%EMAIL%`, `%LINK%` and `%APP_NAME%` are filled in by Firebase. Keep `%LINK%`
exactly as it is: it's the one-time reset link.

## 3. Optional: send from the café's own address

By default the emails come from `noreply@<project-id>.firebaseapp.com`, which
some inboxes send to spam. If the café has its own domain, use **Customize
domain** in the template editor (it asks for DNS records at the café's
domain registrar and can take up to 24 hours to verify).

## 4. Check it

Use **Forgot password?** in the app with a test account and confirm the email
shows the café's name, the new subject and the message above.
