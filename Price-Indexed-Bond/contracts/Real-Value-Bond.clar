;; Inflation-Indexed Bond Smart Contract
;; A comprehensive implementation of Treasury Inflation-Protected Securities (TIPS) style bonds

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-BOND-NOT-FOUND (err u102))
(define-constant ERR-BOND-MATURED (err u103))
(define-constant ERR-BOND-NOT-MATURED (err u104))
(define-constant ERR-INSUFFICIENT-FUNDS (err u105))
(define-constant ERR-INVALID-AMOUNT (err u106))
(define-constant ERR-INVALID-PARAMETERS (err u107))
(define-constant ERR-BOND-ALREADY-REDEEMED (err u108))
(define-constant ERR-ORACLE-NOT-FOUND (err u109))
(define-constant ERR-STALE-DATA (err u110))
(define-constant ERR-INVALID-CPI (err u111))
(define-constant ERR-INVALID-PRINCIPAL (err u112))
(define-constant ERR-INVALID-BOND-ID (err u113))

;; Data Variables
(define-data-var contract-paused bool false)
(define-data-var bond-counter uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var base-cpi uint u1000000) ;; Base CPI scaled by 1,000,000
(define-data-var oracle-address (optional principal) none)
(define-data-var min-bond-amount uint u1000000) ;; Minimum 1 STX
(define-data-var max-maturity-period uint u52560000) ;; Max 10 years in blocks

;; Bond structure
(define-map bonds 
  { bond-id: uint }
  {
    issuer: principal,
    holder: principal,
    principal-amount: uint,
    coupon-rate: uint, ;; Annual coupon rate (scaled by 10000, e.g., 250 = 2.5%)
    issue-block: uint,
    maturity-block: uint,
    issue-cpi: uint,
    redeemed: bool,
    last-coupon-block: uint,
    accrued-interest: uint
  }
)

;; CPI data mapping
(define-map cpi-data
  { block-height: uint }
  {
    cpi-value: uint,
    timestamp: uint,
    reporter: principal
  }
)

;; Oracle whitelist
(define-map authorized-oracles principal bool)

;; Bond holder balances (for fungible token-like behavior)
(define-map balances 
  { owner: principal, bond-id: uint }
  { balance: uint }
)

;; Events
(define-map bond-transfers 
  { bond-id: uint, block: uint }
  { from: principal, to: principal, amount: uint }
)

;; Validation functions
(define-private (is-valid-principal (addr principal))
  (and 
    (not (is-eq addr 'SP000000000000000000002Q6VF78))  ;; Not burn address
    (not (is-eq addr (as-contract tx-sender)))         ;; Not contract address
  )
)

(define-private (is-valid-bond-id (bond-id uint))
  (and 
    (> bond-id u0)
    (<= bond-id (var-get bond-counter))
  )
)

;; Authorization functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-authorized-oracle (oracle principal))
  (default-to false (map-get? authorized-oracles oracle))
)

;; Oracle management functions
(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-contract-owner) ERR-OWNER-ONLY)
    (asserts! (is-valid-principal oracle) ERR-INVALID-PRINCIPAL)
    (ok (map-set authorized-oracles oracle true))
  )
)

(define-public (remove-oracle (oracle principal))
  (begin
    (asserts! (is-contract-owner) ERR-OWNER-ONLY)
    (asserts! (is-valid-principal oracle) ERR-INVALID-PRINCIPAL)
    (ok (map-delete authorized-oracles oracle))
  )
)

(define-public (update-cpi (cpi-value uint))
  (let (
    (current-block stacks-block-height)
  )
    (asserts! (is-authorized-oracle tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> cpi-value u0) ERR-INVALID-CPI)
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (ok (map-set cpi-data 
      { block-height: current-block }
      {
        cpi-value: cpi-value,
        timestamp: u0, ;; Block timestamp not available in Clarity, using placeholder
        reporter: tx-sender
      }
    ))
  )
)

;; Utility functions
(define-private (get-latest-cpi)
  (let (
    (current-block stacks-block-height)
    (cpi-entry (map-get? cpi-data { block-height: current-block }))
  )
    (match cpi-entry
      entry (some (get cpi-value entry))
      (let (
        ;; Look back up to 1000 blocks for latest CPI
        (search-result (fold search-cpi-backwards (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) none))
      )
        search-result
      )
    )
  )
)

(define-private (search-cpi-backwards (offset uint) (acc (optional uint)))
  (match acc
    found-cpi (some found-cpi)
    (let (
      (search-block (- stacks-block-height (* offset u100)))
      (cpi-entry (map-get? cpi-data { block-height: search-block }))
    )
      (match cpi-entry
        entry (some (get cpi-value entry))
        none
      )
    )
  )
)

(define-private (calculate-inflation-adjustment (original-amount uint) (original-cpi uint) (current-cpi uint))
  (if (is-eq original-cpi u0)
    original-amount
    (/ (* original-amount current-cpi) original-cpi)
  )
)

(define-private (calculate-coupon-payment (bond-data (tuple (issuer principal) (holder principal) (principal-amount uint) (coupon-rate uint) (issue-block uint) (maturity-block uint) (issue-cpi uint) (redeemed bool) (last-coupon-block uint) (accrued-interest uint))) (current-cpi uint))
  (let (
    (adjusted-principal (calculate-inflation-adjustment 
      (get principal-amount bond-data)
      (get issue-cpi bond-data)
      current-cpi
    ))
    (blocks-since-last-coupon (- stacks-block-height (get last-coupon-block bond-data)))
    (annual-blocks u52560) ;; Approximately 1 year in blocks
    (coupon-payment (/ (* (* adjusted-principal (get coupon-rate bond-data)) blocks-since-last-coupon) (* u10000 annual-blocks)))
  )
    coupon-payment
  )
)

;; Bond issuance
(define-public (issue-bond (principal-amount uint) (coupon-rate uint) (maturity-blocks uint))
  (let (
    (bond-id (+ (var-get bond-counter) u1))
    (current-block stacks-block-height)
    (current-cpi (unwrap! (get-latest-cpi) ERR-ORACLE-NOT-FOUND))
  )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (>= principal-amount (var-get min-bond-amount)) ERR-INVALID-AMOUNT)
    (asserts! (<= maturity-blocks (var-get max-maturity-period)) ERR-INVALID-PARAMETERS)
    (asserts! (> coupon-rate u0) ERR-INVALID-PARAMETERS)
    (asserts! (<= coupon-rate u2000) ERR-INVALID-PARAMETERS) ;; Max 20% coupon
    
    ;; Transfer STX from issuer to contract
    (try! (stx-transfer? principal-amount tx-sender (as-contract tx-sender)))
    
    ;; Create bond
    (map-set bonds
      { bond-id: bond-id }
      {
        issuer: tx-sender,
        holder: tx-sender,
        principal-amount: principal-amount,
        coupon-rate: coupon-rate,
        issue-block: current-block,
        maturity-block: (+ current-block maturity-blocks),
        issue-cpi: current-cpi,
        redeemed: false,
        last-coupon-block: current-block,
        accrued-interest: u0
      }
    )
    
    ;; Set initial balance
    (map-set balances
      { owner: tx-sender, bond-id: bond-id }
      { balance: principal-amount }
    )
    
    ;; Update treasury and counter
    (var-set treasury-balance (+ (var-get treasury-balance) principal-amount))
    (var-set bond-counter bond-id)
    
    (ok bond-id)
  )
)

;; Bond transfer
(define-public (transfer-bond (bond-id uint) (recipient principal) (amount uint))
  (let (
    (bond-data (unwrap! (map-get? bonds { bond-id: bond-id }) ERR-BOND-NOT-FOUND))
    (sender-balance (default-to u0 (get balance (map-get? balances { owner: tx-sender, bond-id: bond-id }))))
  )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-bond-id bond-id) ERR-INVALID-BOND-ID)
    (asserts! (is-valid-principal recipient) ERR-INVALID-PRINCIPAL)
    (asserts! (not (get redeemed bond-data)) ERR-BOND-ALREADY-REDEEMED)
    (asserts! (>= sender-balance amount) ERR-INSUFFICIENT-FUNDS)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    ;; Update sender balance
    (map-set balances
      { owner: tx-sender, bond-id: bond-id }
      { balance: (- sender-balance amount) }
    )
    
    ;; Update recipient balance
    (let (
      (recipient-balance (default-to u0 (get balance (map-get? balances { owner: recipient, bond-id: bond-id }))))
    )
      (map-set balances
        { owner: recipient, bond-id: bond-id }
        { balance: (+ recipient-balance amount) }
      )
    )
    
    ;; Update holder if full transfer
    (if (is-eq sender-balance amount)
      (map-set bonds
        { bond-id: bond-id }
        (merge bond-data { holder: recipient })
      )
      true
    )
    
    ;; Record transfer
    (map-set bond-transfers
      { bond-id: bond-id, block: stacks-block-height }
      { from: tx-sender, to: recipient, amount: amount }
    )
    
    (ok true)
  )
)

;; Claim coupon payments
(define-public (claim-coupon (bond-id uint))
  (let (
    (bond-data (unwrap! (map-get? bonds { bond-id: bond-id }) ERR-BOND-NOT-FOUND))
    (current-cpi (unwrap! (get-latest-cpi) ERR-ORACLE-NOT-FOUND))
    (holder-balance (default-to u0 (get balance (map-get? balances { owner: tx-sender, bond-id: bond-id }))))
  )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-bond-id bond-id) ERR-INVALID-BOND-ID)
    (asserts! (> holder-balance u0) ERR-NOT-AUTHORIZED)
    (asserts! (not (get redeemed bond-data)) ERR-BOND-ALREADY-REDEEMED)
    (asserts! (< stacks-block-height (get maturity-block bond-data)) ERR-BOND-MATURED)
    
    (let (
      (coupon-payment (calculate-coupon-payment bond-data current-cpi))
      (proportional-payment (/ (* coupon-payment holder-balance) (get principal-amount bond-data)))
    )
      (asserts! (> proportional-payment u0) ERR-INVALID-AMOUNT)
      (asserts! (<= proportional-payment (var-get treasury-balance)) ERR-INSUFFICIENT-FUNDS)
      
      ;; Transfer coupon payment
      (try! (as-contract (stx-transfer? proportional-payment tx-sender tx-sender)))
      
      ;; Update bond data
      (map-set bonds
        { bond-id: bond-id }
        (merge bond-data { 
          last-coupon-block: stacks-block-height,
          accrued-interest: (+ (get accrued-interest bond-data) proportional-payment)
        })
      )
      
      ;; Update treasury balance
      (var-set treasury-balance (- (var-get treasury-balance) proportional-payment))
      
      (ok proportional-payment)
    )
  )
)

;; Redeem bond at maturity
(define-public (redeem-bond (bond-id uint))
  (let (
    (bond-data (unwrap! (map-get? bonds { bond-id: bond-id }) ERR-BOND-NOT-FOUND))
    (current-cpi (unwrap! (get-latest-cpi) ERR-ORACLE-NOT-FOUND))
    (holder-balance (default-to u0 (get balance (map-get? balances { owner: tx-sender, bond-id: bond-id }))))
  )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-bond-id bond-id) ERR-INVALID-BOND-ID)
    (asserts! (> holder-balance u0) ERR-NOT-AUTHORIZED)
    (asserts! (not (get redeemed bond-data)) ERR-BOND-ALREADY-REDEEMED)
    (asserts! (>= stacks-block-height (get maturity-block bond-data)) ERR-BOND-NOT-MATURED)
    
    (let (
      (adjusted-principal (calculate-inflation-adjustment 
        (get principal-amount bond-data)
        (get issue-cpi bond-data)
        current-cpi
      ))
      (proportional-redemption (/ (* adjusted-principal holder-balance) (get principal-amount bond-data)))
      (final-coupon (calculate-coupon-payment bond-data current-cpi))
      (proportional-coupon (/ (* final-coupon holder-balance) (get principal-amount bond-data)))
      (total-payout (+ proportional-redemption proportional-coupon))
    )
      (asserts! (<= total-payout (var-get treasury-balance)) ERR-INSUFFICIENT-FUNDS)
      
      ;; Transfer total payout
      (try! (as-contract (stx-transfer? total-payout tx-sender tx-sender)))
      
      ;; Mark as redeemed if full redemption
      (if (is-eq holder-balance (get principal-amount bond-data))
        (map-set bonds
          { bond-id: bond-id }
          (merge bond-data { redeemed: true })
        )
        true
      )
      
      ;; Clear holder balance
      (map-delete balances { owner: tx-sender, bond-id: bond-id })
      
      ;; Update treasury balance
      (var-set treasury-balance (- (var-get treasury-balance) total-payout))
      
      (ok total-payout)
    )
  )
)

;; Admin functions
(define-public (pause-contract)
  (begin
    (asserts! (is-contract-owner) ERR-OWNER-ONLY)
    (ok (var-set contract-paused true))
  )
)

(define-public (unpause-contract)
  (begin
    (asserts! (is-contract-owner) ERR-OWNER-ONLY)
    (ok (var-set contract-paused false))
  )
)

(define-public (update-min-bond-amount (new-amount uint))
  (begin
    (asserts! (is-contract-owner) ERR-OWNER-ONLY)
    (asserts! (> new-amount u0) ERR-INVALID-AMOUNT)
    (ok (var-set min-bond-amount new-amount))
  )
)

(define-public (emergency-withdraw (amount uint))
  (begin
    (asserts! (is-contract-owner) ERR-OWNER-ONLY)
    (asserts! (<= amount (var-get treasury-balance)) ERR-INSUFFICIENT-FUNDS)
    (try! (as-contract (stx-transfer? amount tx-sender CONTRACT-OWNER)))
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (ok amount)
  )
)

;; Read-only functions
(define-read-only (get-bond (bond-id uint))
  (map-get? bonds { bond-id: bond-id })
)

(define-read-only (get-bond-balance (owner principal) (bond-id uint))
  (default-to u0 (get balance (map-get? balances { owner: owner, bond-id: bond-id })))
)

(define-read-only (get-current-cpi)
  (get-latest-cpi)
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (get-bond-value (bond-id uint))
  (match (map-get? bonds { bond-id: bond-id })
    bond-data 
      (match (get-latest-cpi)
        current-cpi
          (some (calculate-inflation-adjustment 
            (get principal-amount bond-data)
            (get issue-cpi bond-data)
            current-cpi
          ))
        none
      )
    none
  )
)

(define-read-only (calculate-accrued-interest (bond-id uint))
  (match (map-get? bonds { bond-id: bond-id })
    bond-data
      (match (get-latest-cpi)
        current-cpi
          (some (calculate-coupon-payment bond-data current-cpi))
        none
      )
    none
  )
)

(define-read-only (is-bond-mature (bond-id uint))
  (match (map-get? bonds { bond-id: bond-id })
    bond-data (some (>= stacks-block-height (get maturity-block bond-data)))
    none
  )
)

(define-read-only (get-contract-info)
  {
    owner: CONTRACT-OWNER,
    paused: (var-get contract-paused),
    total-bonds: (var-get bond-counter),
    treasury-balance: (var-get treasury-balance),
    base-cpi: (var-get base-cpi),
    min-bond-amount: (var-get min-bond-amount)
  }
)