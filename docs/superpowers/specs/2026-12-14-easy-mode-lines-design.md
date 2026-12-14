# Item lines in easy mode

Date: 2026-12-14. Owner's request: "now build lines in easy mode" (second of the four parts ADR-018 left
out, in the owner's order). Owner's choice of approach: **Stock, plus Other item**.

## Why

Easy mode (Azaria Premium) is for people who read and write little. Today an easy-mode sale is one amount
on the number pad. With the Stock tool they can tap + beside items that left the shelf, but that only takes
them off the stock: the amount is still typed by hand, and invoices and receipts list no items. The full
form has had item lines with a price on every line since ADR-018. Easy mode should get the same result
(a sale whose receipt lists what was sold, and whose amount is the total) without making the person type.

## Approaches considered

1. **Tap items from Stock only.** No typing; only items in Stock can be listed.
2. **Stock, plus Other item (chosen).** As 1, plus one button for something not in Stock: its name on the
   keyboard, its price on the number pad. More flexible; the keyboard appears only for that button.
3. **Typed lines as on the full form.** Simplest to build, but it brings the keyboard back for every sale.

## Design

- **Who sees it:** the easy-mode sale screen, which is Premium only; every Premium shop has the Stock tool
  (ADR-015 as amended), so the stock list is there. A shop with no stock items sees only **Other item**.
- **"What was sold?"** replaces today's stock picker (`SaleItems.vue`) on the easy screen. Each stock item
  shows its name, its price of one, and − / + with the count. + stops at what is on the shelf, as today.
- **An item with a price:** + adds it as a line at that price.
- **An item with no price:** the first + asks for the price of one; the number pad types it, then **Add**.
  That price is for this sale only; it is not saved on the item (setting prices stays in Stock, for the
  owner or a manager).
- **Other item:** opens a small panel: the item's name (keyboard), its price of one (number pad), then
  **Add**. It joins the list with − / + for how many. It moves no stock.
- **The amount follows the items.** While there is a line, the amount box shows the total of the lines
  with "from the items" under it, and the number pad no longer types into it. Removing the last line
  (− to 0) gives back an empty amount. "Paid now" for a part payment still uses the pad.
- **Saving** is the same call as the full form: the lines go as `p_lines`, stock lines with their item, so
  they take the stock off the shelf; the amount is their total; with no description, the item names are the
  description. Today's `p_items` (stock moved with no price) is no longer sent from easy mode.
- **Listen:** the total keeps its speaker, as the amount has today.
- **Offline:** if the stock list never loaded, only Other item is offered; lines save offline as on the
  full form.

## Not changed

No database change. The full form, invoices, receipts, PDFs and Reports already handle lines. Discounts
stay on the full form only. Easy mode's spending screen is unchanged (lines on spending come later).

## Left to the builder

Wording of the new labels (plain words, English, French, Twi), the panel's exact layout, and tests: unit
tests for the line arithmetic in the easy panel, and a browser test that sells two stock items and one
other item in easy mode and finds all three on the receipt, with the stock going down.
