# Changelog

<!-- Format: Keep a Changelog. "##" is a release, "###" a category (Added, Changed, Fixed,
     Security, Limitations). One bullet per user-visible change, written for shop owners.
     This file is the only copy of the release notes. -->

## [Unreleased]

### Added

- **Games.** Open Games from Menu to play Tic-Tac-Toe, Ludo against three computer players, or Block Drop. They work offline and do not change shop records.
- **Premium tools in Menu.** Shops with Premium see their available tools as direct Menu options; shops without Premium see none of them.
- **Who bought and where you bought.** Sales can name a customer even when paid in full, with Walk-in customer as the default. Expenses can name an optional supplier, and recent customers and the five latest expense descriptions are suggested.
- **Suppliers you owe.** When you record spending, choose **Pay later** or **Paid part** and type the supplier's name. **Suppliers** shows what you owe each one and its history, and **Pay supplier** records a payment. Home shows **You owe suppliers** while you owe something. Needs a connection. You can also pay a supplier ahead; the extra pays your next purchase on credit.
- **Count the money** is free for every shop, under Menu.
- **Close the books.** The owner can close every day up to a chosen date in **Settings**. Nothing new can be added there. Only the owner, and people the owner allows, can edit or undo what is there.
- **Charges.** Add a Mobile Money fee or bank charge to a payment, a money move or spending. It is saved as spending under **Charges**, and undoing the entry undoes the charge.
- **Write down a cash difference.** After a count that does not match, the owner or manager can tap **Write it down** and say why, so the book agrees with the money.
- **Day totals in the daybook.** Each day shows money in, money out and the money at close.
- **Choose the day.** Every entry form asks **When did it happen?**: Today, Yesterday or Another day.
- **Account and customer history with a running balance**, newest first, with PDF and Excel downloads. Each line opens its entry.

### Fixed

- Undoing an old entry no longer changes the money for the days before today. Cash movement no longer counts an undone entry as money lost.

### Security

- If the connection drops while you save and you tap Save again, the entry is saved once, not twice.
- A review of the database closed several ways round the app's own checks. Nothing changes on your screens.

### Changed

- **Buttons look the same everywhere.** One shape and height, a solid button for the main action, a soft tinted one for the second choice, and a small press when you tap. Nothing moved.
- **Installing Azaria is easier.** If Azaria is not on your home screen yet, a small box on Home offers it: tap **Install app**. On an iPhone it tells you where to tap. **Later** puts it away for a day, and **Settings** keeps an **Install app** line until Azaria is installed. It is no longer a line in the account menu.
- **About Azaria has its own page.** The story, the five questions as numbered cards, what we believe, who Azaria is for and what it is not, each laid out to be read on a phone. A visitor can create an account from it. One sentence was corrected: the Azaria support team can open a shop to help, and each time is recorded for the owner to see.
- **Home looks tidier.** The money you have sits on one card with each account beside it. Today, This week and This month are one control. Each figure has a small picture: green for money coming in, amber for money going out. The + button is larger, the open tab is marked, and the account menu has pictures beside each line. Nothing moved to a different screen and no figure changed.

### Added

- **Admin product usage metrics.** The Overview now shows the most used feature, most played game, and aggregate ranked counts. It records allow-listed daily totals only, not user or shop names; offline visits are not included.

- **Sign in with a username or an email.** At sign-up, or later in Profile, you can choose a username of 3 to 20 letters, numbers, dots or underscores, starting with a letter. Once saved it cannot be changed. Sign in on any phone with that username or with your email. Forgot password still works by email only.
- **Plus tools are ready when you have Plus.** Stock, Get your money back, Your shop's day, Your week in words, Record for a lender, All your shops, Tax helper and Scan a paper now sit in one row on Home as soon as your shop has Azaria Plus. Nothing to switch on, no trip to the Plus screen. A pharmacy also gets Pharmacy & expiry. Read aloud is on with Plus; switch it off in Settings if you prefer.
- **One shop per account.** A new account can set up one shop. To add a second shop or a branch, that shop needs Azaria Plus (paid, or switched on by the Azaria team), or the team switches on **All your shops** for it. The set-up screen says so instead of showing the form. Shops you already have are not touched.
- **Shop logo and receipt colour for everyone.** Any shop owner or manager can now upload their business logo and choose a colour for invoices and receipts under **Shop details** without needing Azaria Plus. Hiding the Azaria footer stays in Plus.
- **Pharmacy template and Pharmacy management.** Choosing **Pharmacy / chemist** when setting up a shop now seeds pharmacy sales, expense, and stock categories at once. For shops with the gated **Pharmacy & expiry** Plus tool switched on, Azaria also tracks batches, expiry dates (selling earliest expiry first), pack-to-unit receiving, generic name search, expired write-offs, and optional prescription references on sales.
- **Easy spending.** With easy mode on, spending uses the same number pad and pictures as a sale: what kind, which account, then Save.
- **A stronger Plus reminder** in the last day or two before Plus ends (Home card), on top of the week-before reminder.
- **Scan a paper** (early feature for chosen shops). Attach a photo to a sale or spending, or scan a receipt into a draft you check before saving. Azaria reads printed slips on your phone. If that reading is unsure, it may try a stronger reader for handwriting. Nothing is posted until you confirm. Needs a connection. If a figure is missing, type it yourself.
- **For the Azaria team: delete an account.** A superadmin can delete an account from **Accounts** in the Admin console, after typing its email again and giving a reason. An account that owns a shop or has entries in a shop's book cannot be deleted. A second tap while it is saving does not delete twice.
- **For the Azaria team: delete several shops, and find copies.** A superadmin can tick several shops in **Shops** and delete them together, typing how many and a reason. A notice at the top of **Shops** shows shops that look like copies (same owner, same name) with their entries, the empty copies ticked ready to delete.
- **For the Azaria team: delete a shop.** A superadmin can delete a shop and its books from the shop's panel, after typing the shop name again and giving a reason. The people keep their accounts.
- **For the Azaria team: change a shop's kind.** An admin who can change shops can correct the kind of shop from the shop's panel, with a reason. The lists and entries already saved stay as they are.

- **Stock moves with a sale** (for shops with the Stock tool). On the sale form, open **What was sold?** and tap **+** beside each item. Saving the sale takes them off your stock; undoing the sale puts them back. Optional: a sale without it works as before.

- **For the Azaria team: early features.** Nine Plus tools are built and hidden. An admin switches each one on for one shop at a time from the shop's panel. The tools: Get your money back (reminders by WhatsApp with a private "what you owe" link), Your name on your receipts (logo and colour), Your shop's day (closing count and day summary), Your week in words, Stock, Record for a lender, All your shops, Tax helper, and Scan a paper.
- **For the Azaria team:** an account manager who is given admin rights sees only the shops tagged to them.
- **For the Azaria team:** Azaria Plus can be switched on or off for one shop, with a reason, by an admin who has been given that right. An account manager can be given admin rights too.
- **Deposits.** When a customer pays ahead, or pays more than they owe, you can keep the extra as a deposit. Azaria uses it to pay for what they buy next, and shows **Paid ahead** on the customer and **Customers paid ahead** on Home.
- **For the Azaria team:** a limit on how many months a shop earns for its account manager. It is empty (no limit) until a superadmin sets it.
- **Azaria reads to you (Azaria Plus).** Tap the speaker beside a page title or an amount and Azaria says it aloud, in English or French. There is no Twi voice yet.
- **Easy mode (Azaria Plus).** A simple Home with three large buttons, and a sale typed on a number pad with pictures, so no keyboard is needed. Turn it on in Settings, under This phone.
- **Undo.** Straight after a sale is saved, an owner or an admin can tap Undo to take it back.
- **Short tour.** Four screens that show a new shop how Azaria works. It is under Settings, Help.
- **For account managers:** a QR code of your link to show or print, and a statement of what you earned as a PDF.
- **Nothing left on the phone.** When entries are saved on your phone with no connection, a bar at the top of every screen says how many, and Azaria sends them by itself as soon as the connection is back. You can also tap **Send now**. If you sign out while entries are still waiting, Azaria asks first.
- **Settings in groups.** Settings is now arranged as Your shop, Azaria Plus, This phone, You, Help and Your records, each line with a short explanation.
- **Correct your shop's name.** The owner can change the shop's name under Settings, then Shop details. Invoices and receipts already made keep the old name.
- **Your name and password.** Profile now holds your name, your language, and **Change password**.
- **What Azaria Plus gives you.** The Azaria Plus screen now says what you get, puts the free trial first, and shows the price per day and what a longer period saves. Where Plus would help, Azaria offers the trial on the spot; a small card on Home can be closed and stays away for 30 days. Nothing is shown while Azaria is free for everyone.
- **Who told you about Azaria?** When you set up a shop you can type the code, name or phone number of the person who told you. It is optional.
- **Account managers.** A person who brings shops to Azaria gets a code and a link to share, and a page that lists their shops and what they have earned. They never see a shop's sales, customers or money.
- **A new Admin console** for the Azaria team: a dashboard that says what changed and what needs a person, shops and accounts as tables that can be filtered, one panel to act on a shop, and a section for account managers and their payouts.
- **Loans.** Record money you borrow for the business and each payment back, under **Add**, then **Loans**. A loan is kept out of your sales, and paying it back is kept out of your spending. If part of a payment was interest or charges, enter that part and it is saved as spending under "Loan interest". The Loans screen and Home show what is still to pay. For a loan you took before using Azaria, choose "I already received this money". Owners and managers only.

### Changed

- **Read aloud is switched on by you.** It is off until you turn it on in Settings, under Azaria Plus.
- **Changing your password asks for your current one**, and signs your other phones out. If you forgot it, use "Forgot password?" on the sign-in screen.
- **Undoing a payment puts the debt back.** Before, the money was taken back but the customer still showed as paid.
- **Settings is tidier.** "People and phones" is now called **Staff** and is inside Shop details. Privacy and data opens from the bottom of About.
- The Twi wording was rewritten in Asante Twi. It still needs a check by a native speaker.
- When a new version of Azaria is ready, a bar at the top says so, with **Update** and **Later**. Before, the installed app could keep an old version until it was fully closed.
- **Customer links (Azaria Plus).** Send a customer a private link to an invoice or receipt. They open it on any phone, with no account, see the document as it stands in your books, and can download the PDF. With Plus, the WhatsApp button sends the link. Stop sharing turns a link off for good.
- Invoices and receipts now use the approved paper look: a teal ribbon, the number in a small tag, your shop's details, the amount in a dark card (with a tick only when fully paid), and the real stamp. Each one has two buttons: **Download PDF** and **WhatsApp**. The Print button is gone.
- **Receipts with no connection.** If the network is down when you make a receipt for a sale paid now, Azaria saves the sale on your phone and shows a **provisional receipt** you can share on WhatsApp. It is clearly marked and has no number yet. Once the phone syncs, the real, numbered receipt is made automatically.
- Invoices and receipts have a new, cleaner look, on screen and as a PDF: your shop's initials and name, the real payment stamp (Paid, Part paid, Not paid yet or Cancelled), the number, date and customer, **Paid into** (Cash, Mobile Money, Bank or Cheque), what it was for, and the totals. The footer reads "Made with azariabooks.com". Amounts in the PDF now have thousands commas (GHS 1,500.00).
- You can add your **shop phone** under Settings, then Business settings. It is printed on every invoice and receipt, including ones made before.

- On a phone, tapping **+** opens a panel from the bottom of the screen with two big buttons, **Money in** and **Money out**, right where your thumb already is. Recording a customer's payment, moving money, owner money, invoices and receipts are under **Other things** in the same panel. Tap **×**, the dimmed page or your phone's back button to close it.
- On the sale and expense forms, **Save** stays at the bottom of the screen, so you never scroll or reach up to save.
- Recording a sale or an expense is shorter: enter the amount, tap how it was paid, and save. What you sold, the date and a note are under **More options**.
- You can turn on **Bank** and **Cheque** as ways you get paid, under Settings, then Business settings. They are off at first so your choices stay short. You can turn one off again once no money is left in it.
- The example shop name when you set up is now "Sunrise Mini Mart".

### Fixed

- **For the Azaria team:** the shop list in the Admin console no longer fails with "Something went wrong" once there are a few thousand shops. It answers in under a second.

- **For the Azaria team:** a shop suspended, or an account deleted, while the list was still loading no longer shows as unchanged when the list arrives.
- **WhatsApp sends the PDF.** On a phone, the WhatsApp button on an invoice or receipt now sends the PDF itself: choose WhatsApp in your phone's list, then the customer. Before, it sent a link, and for some people nothing was sent. On a computer it still sends the link or the message.
- **One tap, one entry.** On a slow connection, tapping Save twice on a sale, invoice, receipt or payment could save it twice. The button now shows it is busy and a second tap does nothing.
- The closing count and the customer form no longer miss a tap made before the screen has finished loading.
- **Saving on a slow connection.** If you tapped Save on a loan, a pay-back, owner money, moving money or an expense before your accounts had loaded, Azaria showed an error although nothing on the screen was wrong. Save now waits a moment for your accounts and then saves.
- **For the Azaria team:** in the Admin console, a slow connection could put an old list back after a newer search or filter, so a shop just suspended could show as open again, or a deleted account could reappear. The lists now show only the newest answer.
- **Clearer messages when something fails.** If signing in, creating an account or changing a password fails, Azaria now says why in plain words, for example "The email or password is not right" or "No connection". It no longer shows technical text.
- Easier to read: the account rows on Home and some small grey text on the welcome page now have stronger contrast, and the language picker is announced by screen readers.
- Home, the daybook, reports and account statements now count "today", "this week" and "this month" by your shop's own clock. Before, a phone set to another time zone could leave late-evening sales out of today or out of the month.
- A test version had made the invoice and receipt page open without signing in, and showed a made-up "paid" receipt for any number typed into the address. The page is private again and only ever shows a real document from your books.
- A wrong password no longer lets anyone in. A test build had started showing a made-up shop with made-up figures, and receipts with numbers that were not in your books, whenever the connection failed; all of that is removed and never reached the live site.
- **Sign out** is back in the round menu at the top right.
- Invoices and receipts now say what is true: the stamp reads Paid, Part paid, Not paid yet or Cancelled from the real figures. A test build had stamped every invoice "PAID IN FULL" and "Azaria verified", printed "Cash / Mobile Money" whatever the payment, and added a barcode that meant nothing; these never reached the live site.

- If you record a payment that is more than the customer owes, Azaria now asks two short questions to help you: "Did they really give you this much?" and "What is the extra for?". You can change the amount, record only what they owe, or add the new sale. Before, it only showed an error.
- Setting up your shop is shorter: type the shop's name, choose what you do, and you are on Home. Azaria no longer asks for country, currency and time zone (it is set for Ghana for now), and no longer stops at "People and phones" first. Add people later under Settings.
- "Add to home screen" is now in the round menu at the top right, not under Settings.
- Create an account and start at once. Azaria no longer makes you open an email before you can sign in. It asks you to confirm your email with a short code afterwards, and you can tap "Later".
- If you try to create an account with an email that already has one, Azaria now says so and points you to "Sign in".

- The guides are easier to get around. On a phone, one section opens at a time, a "Jump to" list stays under the header, and you can search. On a computer, the contents stay at the side and show where you are.
- Home opens with the money you have right now, then shortcuts for a sale, an expense, a payment and moving money, then your latest entries.
- The daybook groups entries by day, shows money in with a plus and money out with a minus, and names the customer and the account. A credit sale shows what is not yet paid.
- Reports show a breakdown, not just one number: sales by day, money received by account, expenses and stock purchases by category, and customer names for debts.
- Reports download as PDF or Excel. The CSV download is gone.
- Dates read day first, such as 17 Nov.
- The round button at the top right now opens a menu: your shop, switch shop, profile, settings, money accounts, help and sign out.
- Add to home screen is now in the Settings menu, not on the welcome screen or Home.
- The app icon is a teal tile: the letter A, with a flame standing in it.
- A sale saved without a connection says so on the same screen. The daybook opens when the connection is back.
- Recording a payment waits until the amount the customer owes has loaded, so the exact amount owed is accepted.

### Fixed

- The link in a "Forgot password?" email now works in any browser or phone. Before, it only worked in the same browser you asked from, and otherwise showed the email form again.

### Added

- The Azaria support team can now open a shop to help without you allowing it first. Settings, Privacy and data lists each time they did. Anything support adds or corrects is saved under their name.
- Support has a new Admin console with an overview, shops, accounts, discount codes, payments and the team.
- The superadmin adds support team members and chooses what each one may do.
- Support can see every account that signed up, also people who have not made a shop yet.
- Payments can be turned on or off for one shop, apart from everyone else.
- Errors in the app can be reported to the Azaria team automatically, without your figures, customer names or email.
- Azaria is free for every shop for now. The Azaria Plus screen says so and shows no prices until payment starts.
- Support can turn payments on or off for every shop at once, and change the price of each plan, from a new Payments tab.
- Salon is now a choice under "What do you do?" when you set up a shop. A new salon starts with its own lists: Hair, Nails and beauty, and Products sold for money coming in; Tools and repairs, and Towels and cleaning for spending; Hair and beauty supplies for stock.
- Azaria Plus, under Settings. The owner can try it free for 14 days, then pay for 1, 3 or 12 months with Mobile Money or a card on Paystack's page. Recording sales, expenses and debts stays free. Not switched on for real payments yet.
- A discount code from the Azaria team takes a percentage off the price of Azaria Plus.

- An About page with the story behind Azaria and where the name comes from. Anyone can read it, signed in or not.
- A user guide and an admin guide inside the app, under Profile, Guides. Everyone sees the user guide. Owners, admins and the support team also see the admin guide.
- Twi as a third language, next to English and French. The Twi wording still needs a check by a native speaker, and the guides are in English and French only.
- Add a customer or edit a customer's name and phone on the Customers screen.
- The Add menu now has Record payment, Move money and Owner money.
- Record your own money going into the business or coming out. It is not counted as a sale or an expense.
- Support access: in Settings, Privacy and data, the owner can let the Azaria support team look at the shop for 24 hours, 3 days or 7 days, stop it at any time, and see what support did.
- Make an invoice for a customer, or a receipt for money received, and download it as a PDF.
- Sign up, sign in and password reset.
- Create your business with its country, currency and time zone; Cash and Mobile Money accounts and starter categories are set up for you.
- English and French interface.
- Tap Add to home screen to install Azaria and open it like an app.
- Record a sale, including money received now and what a customer still owes.
- Record an everyday expense separately from goods you bought to sell.
- Record a later payment from a customer. The payment reduces what they owe and does not count as another sale.
- Move money between your accounts.
- Reverse a mistaken entry. The original stays, marked reversed.
- Home shows sales, money received, spending, stock purchases, net cash movement, customer debts, and the money in each account.
- Save a sale or an expense on this phone when you are offline, then tap Sync when you reconnect.
- Reports, and a full copy of your business data for the owner.
- Invite someone who already has an Azaria account.
- After you create the shop, add a person and the phone they use. Choose Staff or Admin.
- Help, privacy, and profile screens.

### Security

- Each business's records are isolated; members of one business cannot see another business's data.
- Staff cannot undo an entry, invite an owner, or download the whole business.
- The support team cannot open a shop unless its owner allows it, can only read, and every look is recorded.
- Anything typed into Azaria is kept as plain text. Text that looks like a command, a formula or web code is stored and shown as text and is never run.
- Hidden characters that can disguise text are removed from names and notes. A phone number can hold only a phone number.

### Limitations

- Support access, the report breakdowns and Owner money need a database update that is on the test database only. It has not been applied to the live database yet.
- A later payment, a transfer, and a reversal still need a connection. Only a sale or an expense can wait on the phone.
- Inviting someone works when they already have an Azaria account.
- These newer screens are in the app and have not been tried in a full run yet.
