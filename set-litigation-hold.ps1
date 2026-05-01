Set-Mailbox -Identity "vip_user@domain.com" -LitigationHoldEnabled $true

# or

Set-Mailbox -Identity "vip_user@domain.com" `
            -LitigationHoldEnabled $true `
            -LitigationHoldDuration 2555 `
            -RetentionComment "Mailbox placed on Litigation Hold for compliance."

## 2555 days is exactly 7 years. If you leave out -LitigationHoldDuration, the hold will be indefinite until you manually remove it.
