;; Local Cooperative Banking Smart Contract
;; A transparent lending and interest distribution system for cooperative members

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-member (err u101))
(define-constant err-already-member (err u102))
(define-constant err-insufficient-capital (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-loan-not-found (err u105))
(define-constant err-loan-not-active (err u106))
(define-constant err-invalid-amount (err u107))
(define-constant err-insufficient-collateral (err u108))
(define-constant err-loan-limit-exceeded (err u109))
(define-constant err-repayment-failed (err u110))
(define-constant err-not-authorized (err u111))
(define-constant err-contract-paused (err u112))
(define-constant err-member-has-active-loan (err u113))
(define-constant err-withdrawal-exceeds-balance (err u114))
(define-constant err-insufficient-liquidity (err u115))

;; Minimum capital requirement to join (1000 microSTX)
(define-constant min-capital-requirement u1000000000)

;; Interest rate (10% = 1000 basis points)
(define-constant loan-interest-rate u1000)
(define-constant basis-points u10000)

;; Maximum loan-to-capital ratio (300% = can borrow up to 3x capital)
(define-constant max-loan-ratio u300)

;; Collateral requirement (150% of loan amount)
(define-constant collateral-ratio u150)

;; Data Variables
(define-data-var total-capital uint u0)
(define-data-var total-loans-outstanding uint u0)
(define-data-var total-interest-pool uint u0)
(define-data-var next-loan-id uint u1)
(define-data-var contract-paused bool false)
(define-data-var total-members uint u0)

;; Data Maps
(define-map members
  principal
  {
    capital-contributed: uint,
    shares: uint,
    interest-earned: uint,
    join-block: uint,
    active-loan-id: (optional uint),
    is-active: bool
  }
)

(define-map loans
  uint
  {
    borrower: principal,
    amount: uint,
    collateral: uint,
    interest-rate: uint,
    amount-repaid: uint,
    interest-paid: uint,
    start-block: uint,
    due-block: uint,
    status: (string-ascii 20)
  }
)

(define-map loan-approvals
  uint
  {
    approved-by: principal,
    approved-at: uint
  }
)

;; Read-only functions
(define-read-only (get-member-info (member principal))
  (map-get? members member)
)

(define-read-only (get-loan-info (loan-id uint))
  (map-get? loans loan-id)
)

(define-read-only (get-total-capital)
  (var-get total-capital)
)

(define-read-only (get-total-loans-outstanding)
  (var-get total-loans-outstanding)
)

(define-read-only (get-total-interest-pool)
  (var-get total-interest-pool)
)

(define-read-only (get-available-liquidity)
  (let
    (
      (total-cap (var-get total-capital))
      (outstanding (var-get total-loans-outstanding))
    )
    (if (>= total-cap outstanding)
      (- total-cap outstanding)
      u0
    )
  )
)

(define-read-only (is-member (account principal))
  (match (map-get? members account)
    member-data (get is-active member-data)
    false
  )
)

(define-read-only (calculate-member-interest-share (member principal))
  (let
    (
      (member-data (unwrap! (map-get? members member) u0))
      (member-capital (get capital-contributed member-data))
      (total-cap (var-get total-capital))
      (interest-pool (var-get total-interest-pool))
    )
    (if (> total-cap u0)
      (/ (* interest-pool member-capital) total-cap)
      u0
    )
  )
)

(define-read-only (get-max-loan-amount (member principal))
  (match (map-get? members member)
    member-data
      (let
        (
          (capital (get capital-contributed member-data))
        )
        (/ (* capital max-loan-ratio) u100)
      )
    u0
  )
)

(define-read-only (calculate-loan-interest (loan-amount uint) (blocks-elapsed uint))
  (let
    (
      (annual-interest (/ (* loan-amount loan-interest-rate) basis-points))
      ;; Approximate blocks per year (52560 blocks assuming 10 min blocks)
      (interest-per-block (/ annual-interest u52560))
    )
    (* interest-per-block blocks-elapsed)
  )
)

(define-read-only (get-loan-total-due (loan-id uint) (current-block uint))
  (match (map-get? loans loan-id)
    loan-data
      (let
        (
          (amount (get amount loan-data))
          (blocks-elapsed (- current-block (get start-block loan-data)))
          (interest-due (calculate-loan-interest amount blocks-elapsed))
          (amount-repaid (get amount-repaid loan-data))
          (interest-paid (get interest-paid loan-data))
        )
        (+ (- amount amount-repaid) (- interest-due interest-paid))
      )
    u0
  )
)

(define-read-only (is-contract-paused)
  (var-get contract-paused)
)

;; Private functions
(define-private (assert-not-paused)
  (ok (asserts! (not (var-get contract-paused)) err-contract-paused))
)

(define-private (assert-is-member (account principal))
  (ok (asserts! (is-member account) err-not-member))
)

;; Public functions

;; Join the cooperative by depositing capital
(define-public (join-cooperative (capital-amount uint))
  (let
    (
      (member-exists (is-some (map-get? members tx-sender)))
    )
    (asserts! (not member-exists) err-already-member)
    (asserts! (>= capital-amount min-capital-requirement) err-insufficient-capital)
    (try! (assert-not-paused))
    
    ;; Transfer capital to contract
    (try! (stx-transfer? capital-amount tx-sender (as-contract tx-sender)))
    
    ;; Calculate shares (1:1 ratio with capital for simplicity)
    (let
      (
        (shares capital-amount)
      )
      ;; Register member
      (map-set members tx-sender {
        capital-contributed: capital-amount,
        shares: shares,
        interest-earned: u0,
        join-block: burn-block-height,
        active-loan-id: none,
        is-active: true
      })
      
      ;; Update global state
      (var-set total-capital (+ (var-get total-capital) capital-amount))
      (var-set total-members (+ (var-get total-members) u1))
      
      (ok true)
    )
  )
)

;; Add more capital to existing membership
(define-public (add-capital (additional-amount uint))
  (let
    (
      (member-data (unwrap! (map-get? members tx-sender) err-not-member))
    )
    (asserts! (> additional-amount u0) err-invalid-amount)
    (try! (assert-not-paused))
    
    ;; Transfer additional capital
    (try! (stx-transfer? additional-amount tx-sender (as-contract tx-sender)))
    
    ;; Update member record
    (map-set members tx-sender
      (merge member-data {
        capital-contributed: (+ (get capital-contributed member-data) additional-amount),
        shares: (+ (get shares member-data) additional-amount)
      })
    )
    
    ;; Update total capital
    (var-set total-capital (+ (var-get total-capital) additional-amount))
    
    (ok true)
  )
)

;; Request a loan with collateral
(define-public (request-loan (loan-amount uint) (collateral-amount uint) (duration-blocks uint))
  (let
    (
      (member-data (unwrap! (map-get? members tx-sender) err-not-member))
      (max-loan (get-max-loan-amount tx-sender))
      (required-collateral (/ (* loan-amount collateral-ratio) u100))
      (available-liquidity (get-available-liquidity))
      (loan-id (var-get next-loan-id))
    )
    (asserts! (is-none (get active-loan-id member-data)) err-member-has-active-loan)
    (asserts! (> loan-amount u0) err-invalid-amount)
    (asserts! (<= loan-amount max-loan) err-loan-limit-exceeded)
    (asserts! (>= collateral-amount required-collateral) err-insufficient-collateral)
    (asserts! (<= loan-amount available-liquidity) err-insufficient-liquidity)
    (try! (assert-not-paused))
    
    ;; Transfer collateral to contract
    (try! (stx-transfer? collateral-amount tx-sender (as-contract tx-sender)))
    
    ;; Create loan record
    (map-set loans loan-id {
      borrower: tx-sender,
      amount: loan-amount,
      collateral: collateral-amount,
      interest-rate: loan-interest-rate,
      amount-repaid: u0,
      interest-paid: u0,
      start-block: burn-block-height,
      due-block: (+ burn-block-height duration-blocks),
      status: "pending"
    })
    
    ;; Update member with active loan
    (map-set members tx-sender
      (merge member-data { active-loan-id: (some loan-id) })
    )
    
    ;; Increment loan ID
    (var-set next-loan-id (+ loan-id u1))
    
    (ok loan-id)
  )
)

;; Approve a loan (by contract owner or governance)
(define-public (approve-loan (loan-id uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
      (loan-amount (get amount loan-data))
      (borrower (get borrower loan-data))
    )
    (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
    (asserts! (is-eq (get status loan-data) "pending") err-loan-not-active)
    (try! (assert-not-paused))
    
    ;; Transfer loan amount to borrower
    (try! (as-contract (stx-transfer? loan-amount tx-sender borrower)))
    
    ;; Update loan status
    (map-set loans loan-id
      (merge loan-data { status: "active" })
    )
    
    ;; Record approval
    (map-set loan-approvals loan-id {
      approved-by: tx-sender,
      approved-at: burn-block-height
    })
    
    ;; Update outstanding loans
    (var-set total-loans-outstanding (+ (var-get total-loans-outstanding) loan-amount))
    
    (ok true)
  )
)

;; Repay loan with interest
(define-public (repay-loan (loan-id uint) (repayment-amount uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
      (borrower (get borrower loan-data))
      (total-due (get-loan-total-due loan-id burn-block-height))
    )
    (asserts! (is-eq tx-sender borrower) err-not-authorized)
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! (> repayment-amount u0) err-invalid-amount)
    (try! (assert-not-paused))
    
    ;; Transfer repayment to contract
    (try! (stx-transfer? repayment-amount tx-sender (as-contract tx-sender)))
    
    (let
      (
        (principal-remaining (- (get amount loan-data) (get amount-repaid loan-data)))
        (blocks-elapsed (- burn-block-height (get start-block loan-data)))
        (interest-due (calculate-loan-interest (get amount loan-data) blocks-elapsed))
        (interest-remaining (- interest-due (get interest-paid loan-data)))
        (interest-payment (if (<= repayment-amount interest-remaining)
                            repayment-amount
                            interest-remaining))
        (principal-payment (if (> repayment-amount interest-remaining)
                             (- repayment-amount interest-remaining)
                             u0))
        (new-amount-repaid (+ (get amount-repaid loan-data) principal-payment))
        (new-interest-paid (+ (get interest-paid loan-data) interest-payment))
        (loan-fully-repaid (>= new-amount-repaid (get amount loan-data)))
      )
      ;; Add interest to pool
      (var-set total-interest-pool (+ (var-get total-interest-pool) interest-payment))
      
      ;; Update loan record
      (map-set loans loan-id
        (merge loan-data {
          amount-repaid: new-amount-repaid,
          interest-paid: new-interest-paid,
          status: (if loan-fully-repaid "repaid" "active")
        })
      )
      
      ;; If fully repaid, return collateral and clear active loan
      (if loan-fully-repaid
        (begin
          (try! (as-contract (stx-transfer? (get collateral loan-data) tx-sender borrower)))
          (let
            (
              (member-data (unwrap! (map-get? members borrower) err-not-member))
            )
            (map-set members borrower
              (merge member-data { active-loan-id: none })
            )
            (var-set total-loans-outstanding (- (var-get total-loans-outstanding) (get amount loan-data)))
          )
        )
        true
      )
      
      (ok loan-fully-repaid)
    )
  )
)

;; Withdraw capital from cooperative
(define-public (withdraw-capital (withdrawal-amount uint))
  (let
    (
      (member-data (unwrap! (map-get? members tx-sender) err-not-member))
      (member-capital (get capital-contributed member-data))
      (available-liquidity (get-available-liquidity))
    )
    (asserts! (> withdrawal-amount u0) err-invalid-amount)
    (asserts! (<= withdrawal-amount member-capital) err-withdrawal-exceeds-balance)
    (asserts! (<= withdrawal-amount available-liquidity) err-insufficient-liquidity)
    (asserts! (is-none (get active-loan-id member-data)) err-member-has-active-loan)
    (try! (assert-not-paused))
    
    ;; Transfer capital back to member
    (try! (as-contract (stx-transfer? withdrawal-amount tx-sender tx-sender)))
    
    ;; Update member record
    (let
      (
        (new-capital (- member-capital withdrawal-amount))
      )
      (if (is-eq new-capital u0)
        ;; Deactivate member if withdrawing all capital
        (map-set members tx-sender
          (merge member-data {
            capital-contributed: u0,
            shares: u0,
            is-active: false
          })
        )
        ;; Otherwise update capital and shares
        (map-set members tx-sender
          (merge member-data {
            capital-contributed: new-capital,
            shares: new-capital
          })
        )
      )
    )
    
    ;; Update total capital
    (var-set total-capital (- (var-get total-capital) withdrawal-amount))
    
    (ok true)
  )
)

;; Claim accumulated interest
(define-public (claim-interest)
  (let
    (
      (member-data (unwrap! (map-get? members tx-sender) err-not-member))
      (interest-share (calculate-member-interest-share tx-sender))
    )
    (asserts! (> interest-share u0) err-insufficient-funds)
    (try! (assert-not-paused))
    
    ;; Transfer interest to member
    (try! (as-contract (stx-transfer? interest-share tx-sender tx-sender)))
    
    ;; Update member's earned interest tracking
    (map-set members tx-sender
      (merge member-data {
        interest-earned: (+ (get interest-earned member-data) interest-share)
      })
    )
    
    ;; Deduct from interest pool
    (var-set total-interest-pool (- (var-get total-interest-pool) interest-share))
    
    (ok interest-share)
  )
)

;; Handle defaulted loans (callable by owner)
(define-public (default-loan (loan-id uint))
  (let
    (
      (loan-data (unwrap! (map-get? loans loan-id) err-loan-not-found))
      (borrower (get borrower loan-data))
    )
    (asserts! (is-eq tx-sender contract-owner) err-not-authorized)
    (asserts! (is-eq (get status loan-data) "active") err-loan-not-active)
    (asserts! (> burn-block-height (get due-block loan-data)) err-not-authorized)
    
    ;; Mark loan as defaulted
    (map-set loans loan-id
      (merge loan-data { status: "defaulted" })
    )
    
    ;; Collateral stays with cooperative (already in contract)
    ;; Clear member's active loan
    (let
      (
        (member-data (unwrap! (map-get? members borrower) err-not-member))
      )
      (map-set members borrower
        (merge member-data { active-loan-id: none })
      )
    )
    
    ;; Update outstanding loans
    (var-set total-loans-outstanding (- (var-get total-loans-outstanding) (get amount loan-data)))
    
    ;; Add seized collateral to total capital
    (var-set total-capital (+ (var-get total-capital) (get collateral loan-data)))
    
    (ok true)
  )
)

;; Emergency pause (owner only)
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Resume contract (owner only)
(define-public (resume-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)


