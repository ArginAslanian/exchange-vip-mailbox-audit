# VIP Mailbox Protection Audit

A PowerShell utility to automatically audit high-risk Microsoft 365 executive mailboxes for hidden delegations, litigation hold status, and active security logging. 

## 🛡️ Core Capabilities

- **Detects Ghost Delegations:** Exposes who actually has "Full Access," "Send As," or "Send on Behalf" rights to VIP inboxes.
- **Compliance Ready:** Generates a point-in-time CSV receipt to prove to auditors (SOC 2 / ISO) that executive logging and litigation holds are active.
- **Smart Formatting:** Automatically converts raw Azure AD Object IDs into human-readable Display Names.
- **Zero Setup:** Automatically checks for and installs the required Exchange and Graph modules.

## 🚀 Requirements

When running the script, your admin account will be prompted to consent to these Microsoft Graph permissions:
- `Group.Read.All`
- `GroupMember.Read.All`
- `User.Read.All`

## 💻 How to Use

Open PowerShell and run the script with your admin UPN:

   ```powershell
   .\vip-mailbox-audit-script.ps1 -Username admin@yourtenant.onmicrosoft.com
   ```
The script will automatically generate a timestamped .csv file in the exact same folder where you ran the script.

<img width="1080" height="219" alt="CSV Report" src="https://github.com/user-attachments/assets/c731f5e9-b72d-492b-b3a0-6944b134da6b" />

