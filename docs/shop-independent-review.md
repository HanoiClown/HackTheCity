# Independent shop and receipt review

Scope: read-only production review of current7_GameServer and4_DataAndFactionManager. The reviewer wrote only independent tests and documentation. No Marketplace purchase was performed.

`tests/run_shop_dispatch.py` extracts the actual shipped shop functions, PurchaseProduct handler, dispatch entry point, receipt adapter and prompt-completion callback on every run. Deterministic boundaries replace Roblox Marketplace, account eligibility and time; production branch logic is not copied into the assertions. Latest result:65 passing assertions.

Covered behavior:

- Product metadata/catalog/state requests never open a purchase window; a valid explicit click does.
- Unknown/malformed SKU, wrong universe, Studio, invalid account state, owned cosmetics and capped boosts fail before prompting.
- Safe zone, activity mode, hacking/uploading, combat, stun, life state and dispatch readiness are enforced.
- Conditions and profile identity/revision are revalidated after metadata loading yields.
- Price lookup failure, off-sale/nonfinite info and prompt failure release only the applicable request.
- An in-flight request blocks reentry. A delayed61-second request cannot overwrite, clear or prompt after its newer replacement. Open purchase windows remain pending beyond the metadata timeout.
- Cancellation grants nothing. Another user or a delayed completion for a different old product cannot clear the newer prompt. Delayed old receipts acknowledge delivery without disturbing the newer prompt.
- The server returns PurchaseGranted only after Data.ProcessReceipt reports durable success; errors/uncommitted delivery return NotProcessedYet. The receipt adapter never opens another purchase window.

Two substantive defects found and corrected by the source owners:

1. The original timestamp-only Pending guard let an old slow metadata request prompt after a newer request had replaced it. Root added per-request identity, a Prompted state and product-aware completion handling. The stale-fetch and sequential-product tests now pass.
2. Boost receipt delivery clamped the promised900 seconds to remaining24-hour headroom and still acknowledged the purchase. A delayed receipt could therefore deliver only a fraction of the paid duration. Data owner now leaves that receipt unprocessed until the full duration fits, without writing a tombstone or partial benefit. Its dedicated retry test passes.

The full actual Config/Data receipt suite (`py tests/run_receipts.py`) was independently executed after reviewing the fix:104 assertions passed. It covers durable-before-visible delivery, errors before commit and after an unknown successful commit, idempotence, conflicting receipt identity, repeated UpdateAsync callbacks, lease/future-schema protection, profile resets during storage, save/leave/reload, cap retries, selection and preservation of receipt tombstones. Ordinary saves merge durable rights so an uncertain prior successful write cannot be erased.

No further confirmed money-critical source defect remained after these checks. The boundary mocks do not prove Roblox billing transport, actual storefront prices, user cancellation UI or cloud delivery. Those require the integrating agent's private-experience checks. Studio correctly disables real purchase prompts.
