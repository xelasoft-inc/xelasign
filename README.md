# XelaSign

**Modified by Xelasoft on December 27, 2026 UTC.** This fork of DocuSeal 3.4.4 adds private document preparation, Railway compatibility, dependency updates and a source link. It retains the [AGPLv3 licence](LICENSE) and [additional attribution terms](LICENSE_ADDITIONAL_TERMS). The DocuSeal feature list below describes upstream editions.

<h1 align="center" style="border-bottom: none">
  <div>
    <a href="https://www.docuseal.com">
      <img  alt="DocuSeal" src="https://github.com/user-attachments/assets/38b45682-ffa4-4919-abde-d2d422325c44" width="80" />
      <br>
    </a>
    DocuSeal
  </div>
</h1>
<h3 align="center">
  Open source document filling and signing
</h3>
<p align="center">
  <a href="https://hub.docker.com/r/docuseal/docuseal">
    <img alt="Docker releases" src="https://img.shields.io/docker/v/docuseal/docuseal">
  </a>
  <a href="https://discord.gg/qygYCDGck9">
    <img src="https://img.shields.io/discord/1125112641170448454?logo=discord"/>
  </a>
  <a href="https://twitter.com/intent/follow?screen_name=docusealco">
    <img src="https://img.shields.io/twitter/follow/docusealco?style=social" alt="Follow @docusealco" />
  </a>
</p>
<p>
DocuSeal is an open source platform that provides secure and efficient digital document signing and processing. Create PDF forms to have them filled and signed online on any device with an easy-to-use, mobile-optimized web tool.
</p>
<h2 align="center">
  <a href="https://demo.docuseal.tech">✨ Live Demo</a>
  <span>|</span>
  <a href="https://docuseal.com/sign_up">☁️ Try in Cloud</a>
</h2>

[![Demo](https://github.com/user-attachments/assets/8344a341-96cf-4df3-aaae-5458a21a65b3)](https://demo.docuseal.tech)

## Features
- PDF form fields builder (WYSIWYG)
- 12 field types available (Signature, Date, File, Checkbox etc.)
- Multiple submitters per document
- Automated emails via SMTP
- Files storage on disk or AWS S3, Google Storage, Azure Cloud
- Automatic PDF eSignature
- PDF signature verification
- User management
- Mobile-optimized signing
- 7 UI languages with signing available in 14 languages
- API and Webhooks for integrations
- Easy to deploy in minutes
- Mobile apps for [iOS](https://apps.apple.com/us/app/docuseal-e-signature/id6823564236) and [Android](https://play.google.com/store/apps/details?id=com.docuseal.app)

## Pro Features
- Company logo and white-label
- User roles
- Automated reminders
- Invitation and identity verification via SMS
- Conditional fields and formulas
- Bulk send with CSV, XLSX spreadsheet import
- SSO / SAML
- Template creation with HTML API ([Guide](https://www.docuseal.com/guides/create-pdf-document-fillable-form-with-html-api))
- Template creation with PDF or DOCX and field tags API ([Guide](https://www.docuseal.com/guides/use-embedded-text-field-tags-in-the-pdf-to-create-a-fillable-form))
- Embedded signing form ([React](https://github.com/docusealco/docuseal-react), [Vue](https://github.com/docusealco/docuseal-vue), [Angular](https://github.com/docusealco/docuseal-angular) or [JavaScript](https://www.docuseal.com/docs/embedded))
- Embedded document form builder ([React](https://github.com/docusealco/docuseal-react), [Vue](https://github.com/docusealco/docuseal-vue), [Angular](https://github.com/docusealco/docuseal-angular) or [JavaScript](https://www.docuseal.com/docs/embedded))
- [Learn more](https://www.docuseal.com/pricing)

## Build XelaSign

Use a clean checkout of the published release commit. Docker builds the server and assets, verifies downloaded files and prepares the local HTMLFlow dependency. To install JavaScript dependencies outside Docker on Linux, run `sh .github/workflows/prepare-htmlflow.sh` once before `yarn install --frozen-lockfile`.

```sh
export XELASIGN_SOURCE_REVISION="$(git rev-parse HEAD)"
docker build -t "xelasign:$XELASIGN_SOURCE_REVISION" .
```

The Compose example is for an empty, private test installation. Supply a test hostname in `HOST`. Run `docker compose up --build` with the same exported revision. Keep the PostgreSQL volume and `/data/docuseal` together. For an upgrade, freeze writers and back up the database, files, settings and job state before migrating. Set `RUN_MIGRATIONS=false` on every process, run `bundle exec rails db:migrate` once from the application directory and verify the result before reopening traffic. Restore the matched backup and previous image on failure. Verify public access to the corresponding source and both licence files at the displayed revision before launch.

### Private preparation

Preparation is disabled by default. Use PostgreSQL, an HTTPS origin, a dedicated single-user account without webhooks, private disk storage and the image's VIPS restrictions. Pin the user and account with `XELASIGN_PREPARE_USER_ID` and `XELASIGN_PREPARE_ACCOUNT_ID`. Set `XELASIGN_PREPARE_ORIGIN` to the canonical HTTPS origin without a trailing slash. Store only the SHA-256 hex digest of a random 64-character lowercase hexadecimal bearer token in `XELASIGN_PREPARE_SHA256`. Keep the token in the authorized client's private configuration. Set `XELASIGN_PREPARE_ENABLED=true` after verifying isolation. Optional `XELASIGN_PREPARE_TEMPLATE_IDS` is a comma-separated list of approved private template IDs.

Use `POST /api/preparations` for an unsigned request with a stable UUID, `GET /api/preparations/:id` for status and `GET /api/preparations/:id/evidence` after completion. Treat returned URLs as private bearer credentials. Disabling preparation stops API access. Previously issued links must be revoked separately by archiving the submission. See [request tests](spec/requests/preparations_spec.rb) for a synthetic request.

## For Businesses
### Integrate seamless document signing into your web or mobile apps with DocuSeal

At DocuSeal we have expertise and technologies to make documents creation, filling, signing and processing seamlessly integrated with your product. We specialize in working with various industries, including **Banking, Healthcare, Transport, Real Estate, eCommerce, KYC, CRM, and other software products** that require bulk document signing. By leveraging DocuSeal, we can assist in reducing the overall cost of developing and processing electronic documents while ensuring security and compliance with local electronic document laws.

[Book a Meeting](https://www.docuseal.com/contact)

## License

Distributed under the AGPLv3 License with Section 7(b) Additional Terms. See [LICENSE](https://github.com/docusealco/docuseal/blob/master/LICENSE) and [LICENSE_ADDITIONAL_TERMS](https://github.com/docusealco/docuseal/blob/master/LICENSE_ADDITIONAL_TERMS) for more information.
Unless otherwise noted, all files © 2023-2026 DocuSeal LLC.

## Tools

- [Signature Maker](https://www.docuseal.com/online-signature)
- [Sign Document Online](https://www.docuseal.com/sign-documents-online)
- [Fill PDF Online](https://www.docuseal.com/fill-pdf)
