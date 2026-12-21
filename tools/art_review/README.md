# Character fidelity audit

This developer-only tool compares selected local PNG references and game
captures. It creates a private Markdown review only when explicitly run with
`--send`. It never edits game assets.

## Preview

Choose at least one reference and one capture, with six images maximum in
total. Each PNG must be at most 2048 by 2048 pixels and 40 MiB. Supply references
in order, then captures. For the Chibi pilot, use the everyday turnaround,
approved face sheet and hair-shapes sheet as references 1, 2 and 3.

```sh
python3 tools/art_review/audit.py \
  --reference /private/reference-1.png \
  --reference /private/reference-2.png \
  --reference /private/reference-3.png \
  --capture /private/game-capture.png \
  --output /private/new-review.md
```

Use actual absolute paths for the output and an existing private directory.
The output must not already exist. Preview validates the images and reports
their dimensions. It performs no Keychain lookup, network request, ledger
update or report write.

## Send one review

On macOS, save the API key in a generic password entry in Keychain Access.
Use the current macOS account name for the account and
`Strawberry Hollow Art API` for the service. The key must have access to the
pinned model. Keep it out of shell history, Git and screenshots.

Add `--send` to the same command after checking the preview. This authorizes
one request to the OpenAI Responses API using `gpt-4.1-2025-04-14`. The tool
sends the selected image pixels and one fixed review prompt. Filenames and
nonessential PNG metadata are removed. Use sRGB images for consistent colour
interpretation. The request disables storage and tools and caps output at
2,500 tokens. Redirects and automatic retries are disabled. API errors do not
print response bodies or credentials.

Each attempted request reserves $0.15 in a locked local ledger under
`~/Library/Application Support/Strawberry Hollow/art-review/usage.json`.
Reservations persist across runs, including failed or uncertain requests.
The $5 ceiling permits at most 33 attempts. The ledger is a local limit and
cannot enforce account-wide billing. Do not delete it to bypass the limit.

The report includes an estimate using $2 per million input tokens and $8 per
million output tokens. This is a planning estimate. Check
[OpenAI pricing](https://platform.openai.com/pricing/) and account billing for
current rates. The pinned model may become unavailable. The tool does not
switch models automatically.

Reports are created with private file permissions and never overwrite an
existing file. Keep reports and original images outside the repository. A
failed request leaves its reservation in place. A failed report write may
also follow a completed paid request.

## Offline tests

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tools/art_review -v
```

Tests use temporary files and mocked Keychain and HTTP operations. They
exercise preview, PNG validation and metadata removal, request construction,
private outputs, error handling and concurrent ledger reservations.

## Authentication troubleshooting

If OpenAI returns HTTP 401, check the project and replace the saved credential
before sending images again. In Keychain Access, open the generic password
named `Strawberry Hollow Art API` for your current macOS account, replace
its password with the complete project key and save changes. Avoid the
`security` command's interactive password prompt for long keys. It can
truncate the pasted value.

Keep the key out of chat, shell arguments, reports and issue comments.
