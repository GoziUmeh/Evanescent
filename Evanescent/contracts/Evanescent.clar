;; Evanescent - Decentralized Hedge Fund
;; A sophisticated DeFi protocol for pooled investment with democratic strategy governance
;; and performance-based fee structures on Stacks blockchain

;; ============================================================================
;; Constants & Error Codes
;; ============================================================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-INITIALIZED (err u101))
(define-constant ERR-NOT-INITIALIZED (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-INSUFFICIENT-BALANCE (err u104))
(define-constant ERR-INVALID-STRATEGY (err u105))
(define-constant ERR-STRATEGY-ALREADY-EXISTS (err u106))
(define-constant ERR-VOTING-CLOSED (err u107))
(define-constant ERR-ALREADY-VOTED (err u108))
(define-constant ERR-INVALID-PERCENTAGE (err u109))
(define-constant ERR-LOCKUP-ACTIVE (err u110))
(define-constant ERR-NO-SHARES (err u111))
(define-constant ERR-STRATEGY-NOT-APPROVED (err u112))
(define-constant ERR-EXECUTION-FAILED (err u113))
(define-constant ERR-HIGH-WATER-MARK-NOT-EXCEEDED (err u114))
(define-constant ERR-PAUSED (err u115))
(define-constant ERR-MINIMUM-NOT-MET (err u116))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant PRECISION u1000000) ;; 6 decimal places for percentage calculations
(define-constant MIN-DEPOSIT u1000000) ;; 1 STX minimum deposit
(define-constant LOCKUP-PERIOD u144) ;; ~1 day in blocks (~10 min blocks)
(define-constant VOTING-PERIOD u1008) ;; ~1 week in blocks
(define-constant PERFORMANCE-FEE-RATE u200000) ;; 20% (20 * PRECISION / 100)
(define-constant MANAGEMENT-FEE-RATE u20000) ;; 2% annually (2 * PRECISION / 100)
(define-constant QUORUM-THRESHOLD u300000) ;; 30% of total shares must vote

;; ============================================================================
;; Data Variables
;; ============================================================================

(define-data-var contract-initialized bool false)
(define-data-var contract-paused bool false)
(define-data-var fund-manager principal CONTRACT-OWNER)
(define-data-var total-assets uint u0)
(define-data-var total-shares uint u0)
(define-data-var share-price uint PRECISION) ;; Initial price: 1 STX = 1 share
(define-data-var high-water-mark uint PRECISION) ;; Track highest NAV for performance fees
(define-data-var last-fee-collection uint u0)
(define-data-var strategy-nonce uint u0)
(define-data-var proposal-nonce uint u0)

;; ============================================================================
;; Data Maps
;; ============================================================================

;; Investor data
(define-map investor-shares
    principal
    {
        shares: uint,
        deposit-block: uint,
        total-deposited: uint,
        total-withdrawn: uint
    }
)

;; Investment strategies
(define-map strategies
    uint ;; strategy-id
    {
        name: (string-ascii 50),
        description: (string-ascii 200),
        target-allocation: uint, ;; Percentage in PRECISION format
        current-allocation: uint,
        status: (string-ascii 20), ;; "proposed", "active", "inactive"
        created-by: principal,
        created-at: uint,
        total-invested: uint,
        total-returns: uint
    }
)

;; Strategy proposals for voting
(define-map strategy-proposals
    uint ;; proposal-id
    {
        strategy-id: uint,
        voting-ends: uint,
        votes-for: uint,
        votes-against: uint,
        executed: bool,
        action: (string-ascii 20) ;; "activate", "deactivate", "adjust"
    }
)

;; Track votes per investor per proposal
(define-map proposal-votes
    { proposal-id: uint, voter: principal }
    { voted-for: bool, shares-voted: uint }
)

;; Performance tracking
(define-map performance-snapshots
    uint ;; block-height
    {
        nav: uint, ;; Net Asset Value
        total-shares: uint,
        share-price: uint
    }
)

;; Fee tracking
(define-map collected-fees
    principal ;; fee recipient
    { total-performance-fees: uint, total-management-fees: uint }
)

;; ============================================================================
;; Read-Only Functions - Fund Information
;; ============================================================================

(define-read-only (get-fund-info)
    (ok {
        total-assets: (var-get total-assets),
        total-shares: (var-get total-shares),
        share-price: (var-get share-price),
        high-water-mark: (var-get high-water-mark),
        fund-manager: (var-get fund-manager),
        is-paused: (var-get contract-paused)
    })
)

(define-read-only (get-investor-info (investor principal))
    (ok (default-to
        { shares: u0, deposit-block: u0, total-deposited: u0, total-withdrawn: u0 }
        (map-get? investor-shares investor)
    ))
)

(define-read-only (get-strategy (strategy-id uint))
    (ok (map-get? strategies strategy-id))
)

(define-read-only (get-proposal (proposal-id uint))
    (ok (map-get? strategy-proposals proposal-id))
)

(define-read-only (calculate-withdrawal-value (investor principal))
    (let (
        (investor-data (unwrap! (map-get? investor-shares investor) ERR-NO-SHARES))
        (shares (get shares investor-data))
        (current-price (var-get share-price))
    )
        (ok (/ (* shares current-price) PRECISION))
    )
)

(define-read-only (get-voting-power (investor principal))
    (ok (get shares (default-to
        { shares: u0, deposit-block: u0, total-deposited: u0, total-withdrawn: u0 }
        (map-get? investor-shares investor)
    )))
)

(define-read-only (has-voted (proposal-id uint) (voter principal))
    (ok (is-some (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })))
)

;; ============================================================================
;; Public Functions - Fund Management
;; ============================================================================

(define-public (initialize)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (not (var-get contract-initialized)) ERR-ALREADY-INITIALIZED)
        (var-set contract-initialized true)
        (var-set last-fee-collection stacks-block-height)
        (ok true)
    )
)

(define-public (deposit (amount uint))
    (let (
        (sender tx-sender)
        (current-price (var-get share-price))
        (shares-to-mint (/ (* amount PRECISION) current-price))
        (existing-investor (map-get? investor-shares sender))
    )
        ;; Validations
        (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
        (asserts! (not (var-get contract-paused)) ERR-PAUSED)
        (asserts! (>= amount MIN-DEPOSIT) ERR-MINIMUM-NOT-MET)
        (asserts! (> shares-to-mint u0) ERR-INVALID-AMOUNT)
        
        ;; Transfer STX to contract
        (try! (stx-transfer? amount sender (as-contract tx-sender)))
        
        ;; Update investor shares
        (match existing-investor
            investor-data
            (map-set investor-shares sender {
                shares: (+ (get shares investor-data) shares-to-mint),
                deposit-block: stacks-block-height,
                total-deposited: (+ (get total-deposited investor-data) amount),
                total-withdrawn: (get total-withdrawn investor-data)
            })
            (map-set investor-shares sender {
                shares: shares-to-mint,
                deposit-block: stacks-block-height,
                total-deposited: amount,
                total-withdrawn: u0
            })
        )
        
        ;; Update fund totals
        (var-set total-assets (+ (var-get total-assets) amount))
        (var-set total-shares (+ (var-get total-shares) shares-to-mint))
        
        (ok { shares-minted: shares-to-mint, amount-deposited: amount })
    )
)

(define-public (withdraw (shares-to-burn uint))
    (let (
        (sender tx-sender)
        (investor-data (unwrap! (map-get? investor-shares sender) ERR-NO-SHARES))
        (investor-shares-amount (get shares investor-data))
        (deposit-block (get deposit-block investor-data))
        (current-price (var-get share-price))
        (withdrawal-amount (/ (* shares-to-burn current-price) PRECISION))
    )
        ;; Validations
        (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
        (asserts! (> shares-to-burn u0) ERR-INVALID-AMOUNT)
        (asserts! (<= shares-to-burn investor-shares-amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (>= stacks-block-height (+ deposit-block LOCKUP-PERIOD)) ERR-LOCKUP-ACTIVE)
        (asserts! (<= withdrawal-amount (var-get total-assets)) ERR-INSUFFICIENT-BALANCE)
        
        ;; Update investor data
        (map-set investor-shares sender {
            shares: (- investor-shares-amount shares-to-burn),
            deposit-block: (get deposit-block investor-data),
            total-deposited: (get total-deposited investor-data),
            total-withdrawn: (+ (get total-withdrawn investor-data) withdrawal-amount)
        })
        
        ;; Update fund totals
        (var-set total-shares (- (var-get total-shares) shares-to-burn))
        (var-set total-assets (- (var-get total-assets) withdrawal-amount))
        
        ;; Transfer STX to investor
        (try! (as-contract (stx-transfer? withdrawal-amount tx-sender sender)))
        
        (ok { shares-burned: shares-to-burn, amount-withdrawn: withdrawal-amount })
    )
)

;; ============================================================================
;; Public Functions - Strategy Management
;; ============================================================================

(define-public (propose-strategy 
    (name (string-ascii 50))
    (description (string-ascii 200))
    (target-allocation uint)
)
    (let (
        (strategy-id (+ (var-get strategy-nonce) u1))
    )
        ;; Validations
        (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
        (asserts! (is-eq tx-sender (var-get fund-manager)) ERR-NOT-AUTHORIZED)
        (asserts! (<= target-allocation PRECISION) ERR-INVALID-PERCENTAGE)
        
        ;; Create strategy
        (map-set strategies strategy-id {
            name: name,
            description: description,
            target-allocation: target-allocation,
            current-allocation: u0,
            status: "proposed",
            created-by: tx-sender,
            created-at: stacks-block-height,
            total-invested: u0,
            total-returns: u0
        })
        
        (var-set strategy-nonce strategy-id)
        (ok strategy-id)
    )
)

(define-public (create-strategy-proposal (strategy-id uint) (action (string-ascii 20)))
    (let (
        (proposal-id (+ (var-get proposal-nonce) u1))
        (strategy (unwrap! (map-get? strategies strategy-id) ERR-INVALID-STRATEGY))
    )
        ;; Validations
        (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
        (asserts! (is-eq tx-sender (var-get fund-manager)) ERR-NOT-AUTHORIZED)
        
        ;; Create proposal
        (map-set strategy-proposals proposal-id {
            strategy-id: strategy-id,
            voting-ends: (+ stacks-block-height VOTING-PERIOD),
            votes-for: u0,
            votes-against: u0,
            executed: false,
            action: action
        })
        
        (var-set proposal-nonce proposal-id)
        (ok proposal-id)
    )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
    (let (
        (sender tx-sender)
        (proposal (unwrap! (map-get? strategy-proposals proposal-id) ERR-INVALID-STRATEGY))
        (investor-data (unwrap! (map-get? investor-shares sender) ERR-NO-SHARES))
        (voting-power (get shares investor-data))
        (existing-vote (map-get? proposal-votes { proposal-id: proposal-id, voter: sender }))
    )
        ;; Validations
        (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
        (asserts! (is-none existing-vote) ERR-ALREADY-VOTED)
        (asserts! (< stacks-block-height (get voting-ends proposal)) ERR-VOTING-CLOSED)
        (asserts! (> voting-power u0) ERR-NO-SHARES)
        
        ;; Record vote
        (map-set proposal-votes 
            { proposal-id: proposal-id, voter: sender }
            { voted-for: vote-for, shares-voted: voting-power }
        )
        
        ;; Update proposal tallies
        (if vote-for
            (map-set strategy-proposals proposal-id
                (merge proposal { votes-for: (+ (get votes-for proposal) voting-power) })
            )
            (map-set strategy-proposals proposal-id
                (merge proposal { votes-against: (+ (get votes-against proposal) voting-power) })
            )
        )
        
        (ok true)
    )
)

(define-public (execute-proposal (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? strategy-proposals proposal-id) ERR-INVALID-STRATEGY))
        (strategy-id (get strategy-id proposal))
        (strategy (unwrap! (map-get? strategies strategy-id) ERR-INVALID-STRATEGY))
        (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
        (quorum-met (>= (* total-votes PRECISION) (* (var-get total-shares) QUORUM-THRESHOLD)))
        (approved (> (get votes-for proposal) (get votes-against proposal)))
    )
        ;; Validations
        (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
        (asserts! (is-eq tx-sender (var-get fund-manager)) ERR-NOT-AUTHORIZED)
        (asserts! (>= stacks-block-height (get voting-ends proposal)) ERR-VOTING-CLOSED)
        (asserts! (not (get executed proposal)) ERR-EXECUTION-FAILED)
        (asserts! quorum-met ERR-EXECUTION-FAILED)
        (asserts! approved ERR-STRATEGY-NOT-APPROVED)
        
        ;; Mark as executed
        (map-set strategy-proposals proposal-id
            (merge proposal { executed: true })
        )
        
        ;; Execute action
        (if (is-eq (get action proposal) "activate")
            (map-set strategies strategy-id
                (merge strategy { status: "active" })
            )
            (if (is-eq (get action proposal) "deactivate")
                (map-set strategies strategy-id
                    (merge strategy { status: "inactive" })
                )
                true
            )
        )
        
        (ok true)
    )
)

;; ============================================================================
;; Public Functions - Fee Management
;; ============================================================================

(define-public (collect-management-fees)
    (let (
        (manager (var-get fund-manager))
        (blocks-since-last (- stacks-block-height (var-get last-fee-collection)))
        (annual-blocks u52560) ;; Approximate blocks per year
        (assets (var-get total-assets))
        (fee-amount (/ (* (* assets MANAGEMENT-FEE-RATE) blocks-since-last) (* PRECISION annual-blocks)))
        (existing-fees (default-to { total-performance-fees: u0, total-management-fees: u0 }
            (map-get? collected-fees manager)))
    )
        ;; Validations
        (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
        (asserts! (is-eq tx-sender manager) ERR-NOT-AUTHORIZED)
        (asserts! (> fee-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (<= fee-amount assets) ERR-INSUFFICIENT-BALANCE)
        
        ;; Update fee collection timestamp
        (var-set last-fee-collection stacks-block-height)
        
        ;; Record fees
        (map-set collected-fees manager {
            total-performance-fees: (get total-performance-fees existing-fees),
            total-management-fees: (+ (get total-management-fees existing-fees) fee-amount)
        })
        
        ;; Deduct from total assets
        (var-set total-assets (- assets fee-amount))
        
        ;; Transfer fees
        (try! (as-contract (stx-transfer? fee-amount tx-sender manager)))
        
        (ok fee-amount)
    )
)

(define-public (collect-performance-fees)
    (let (
        (manager (var-get fund-manager))
        (current-nav (var-get share-price))
        (hwm (var-get high-water-mark))
        (shares (var-get total-shares))
        (existing-fees (default-to { total-performance-fees: u0, total-management-fees: u0 }
            (map-get? collected-fees manager)))
    )
        ;; Validations
        (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
        (asserts! (is-eq tx-sender manager) ERR-NOT-AUTHORIZED)
        (asserts! (> current-nav hwm) ERR-HIGH-WATER-MARK-NOT-EXCEEDED)
        
        (let (
            (performance-gain (- current-nav hwm))
            (total-gain-value (/ (* performance-gain shares) PRECISION))
            (fee-amount (/ (* total-gain-value PERFORMANCE-FEE-RATE) PRECISION))
        )
            (asserts! (> fee-amount u0) ERR-INVALID-AMOUNT)
            (asserts! (<= fee-amount (var-get total-assets)) ERR-INSUFFICIENT-BALANCE)
            
            ;; Update high water mark
            (var-set high-water-mark current-nav)
            
            ;; Record fees
            (map-set collected-fees manager {
                total-performance-fees: (+ (get total-performance-fees existing-fees) fee-amount),
                total-management-fees: (get total-management-fees existing-fees)
            })
            
            ;; Deduct from total assets
            (var-set total-assets (- (var-get total-assets) fee-amount))
            
            ;; Transfer fees
            (try! (as-contract (stx-transfer? fee-amount tx-sender manager)))
            
            (ok fee-amount)
        )
    )
)

;; ============================================================================
;; Public Functions - Administrative
;; ============================================================================

(define-public (update-nav (new-nav uint))
    (begin
        ;; Validations
        (asserts! (var-get contract-initialized) ERR-NOT-INITIALIZED)
        (asserts! (is-eq tx-sender (var-get fund-manager)) ERR-NOT-AUTHORIZED)
        (asserts! (> new-nav u0) ERR-INVALID-AMOUNT)
        
        ;; Update share price
        (var-set share-price new-nav)
        
        ;; Record snapshot
        (map-set performance-snapshots stacks-block-height {
            nav: new-nav,
            total-shares: (var-get total-shares),
            share-price: new-nav
        })
        
        (ok new-nav)
    )
)

(define-public (pause-contract)
    (begin
        (asserts! (is-eq tx-sender (var-get fund-manager)) ERR-NOT-AUTHORIZED)
        (var-set contract-paused true)
        (ok true)
    )
)

(define-public (unpause-contract)
    (begin
        (asserts! (is-eq tx-sender (var-get fund-manager)) ERR-NOT-AUTHORIZED)
        (var-set contract-paused false)
        (ok true)
    )
)

(define-public (transfer-management (new-manager principal))
    (begin
        (asserts! (is-eq tx-sender (var-get fund-manager)) ERR-NOT-AUTHORIZED)
        (var-set fund-manager new-manager)
        (ok true)
    )
)