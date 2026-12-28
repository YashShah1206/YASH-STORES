# Phone acceptance checklist for Phase 1

Use these checks after completing [Windows setup](windows-setup.md). They have not been verified on an Android device yet. Use fictional entries only. The local development catalogue has no automatic reset.

1. Open the debug app. Sign in as the owner. Give the phone a recognizable device label.
2. In **Team**, add separate test accounts for an admin, billing user and viewer. Use distinct passwords. Do not share the owner login.
3. Open **Categories**. Create a category, then add a subcategory by selecting the first one as its parent. Rename the child. Verify that a duplicate name under the same parent is rejected.
4. In **Products**, tap **+ Product**. Enter a new name, SKU, category and smallest inventory unit. Add opening stock of 25 and a minimum of 5. Set purchase, selling and wholesale prices to ₹9, ₹12 and ₹10.50 respectively. Check the quantity and prices after saving.
5. Search by part of the name, SKU and brand. Try a duplicate SKU with different casing. Only one product should exist. Check that fractional stock and prices with more than two decimal places are refused.
6. Edit the threshold and save. The stock and unit must stay unchanged. Archive the product and confirm that it appears under **Archived**. Edit it there and turn **Active** back on.
7. Use the account icon to sign out. Check that the admin can edit products, while billing and viewer users cannot see purchase costs or change the catalogue. Only the owner should see **Team**.
8. On another connected test device or a second client session, open the same product and save an edit. The first device's old edit should fail. Close and reopen the form, then review before re-entering the change.
9. Sign in again after closing the app. When the network is available the phone should restore a valid session. Disable a staff account from the owner login and check that further protected requests from that account fail.
10. Disconnect the API while loading the list. Verify that the error offers a retry and an unsuccessful save is not reported as successful. Restart the API and reconnect. Check light and dark system themes and a small phone screen.

Use refresh to see other devices' changes. Live updates, sales, aliases, stock adjustments and offline operation belong to later phases. If a save times out, check the catalogue before re-entering data.
