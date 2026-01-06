;; Digital Inheritance Vault Smart Contract
;; Enables secure, time-locked inheritance distribution of digital assets

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_VAULT_EXISTS (err u101))
(define-constant ERR_VAULT_NOT_FOUND (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_INVALID_THRESHOLD (err u104))
(define-constant ERR_BENEFICIARY_EXISTS (err u105))
(define-constant ERR_BENEFICIARY_NOT_FOUND (err u106))
(define-constant ERR_INVALID_SHARE (err u107))
(define-constant ERR_VAULT_NOT_ACTIVE (err u108))
(define-constant ERR_VAULT_ALREADY_ACTIVATED (err u109))
(define-constant ERR_INSUFFICIENT_BALANCE (err u110))
(define-constant ERR_SHARES_EXCEED_LIMIT (err u111))
(define-constant ERR_NOT_ELIGIBLE (err u112))
(define-constant ERR_ALREADY_CLAIMED (err u113))
(define-constant ERR_GRACE_PERIOD_ACTIVE (err u114))
(define-constant ERR_ACTIVATION_NOT_PENDING (err u115))
(define-constant ERR_TOO_MANY_BENEFICIARIES (err u116))
(define-constant ERR_VAULT_COMPLETED (err u117))
(define-constant ERR_TRANSFER_FAILED (err u118))

(define-constant MAX_BENEFICIARIES u20)
(define-constant TOTAL_SHARES u10000) ;; Represents 100.00%
(define-constant MIN_SHARE u100) ;; Represents 1.00%
(define-constant MIN_INACTIVITY_THRESHOLD u144) ;; Minimum ~1 day
(define-constant MIN_GRACE_PERIOD u72) ;; Minimum ~12 hours

;; Vault status enumeration
(define-constant STATUS_ACTIVE "active")
(define-constant STATUS_PENDING "pending-activation")
(define-constant STATUS_ACTIVATED "activated")
(define-constant STATUS_COMPLETED "completed")
(define-constant STATUS_CANCELLED "cancelled")

;; Data Variables
(define-data-var total-vaults-created uint u0)

;; Data Maps

;; Main vault storage
(define-map vaults
  { owner: principal }
  {
    balance: uint,
    status: (string-ascii 20),
    last-heartbeat: uint,
    inactivity-threshold: uint,
    grace-period: uint,
    activation-block: uint,
    total-beneficiaries: uint,
    created-at: uint
  }
)

;; Beneficiary allocation storage
(define-map beneficiaries
  { vault-owner: principal, beneficiary: principal }
  {
    share-percentage: uint,
    priority: uint,
    claimed: bool,
    added-at: uint
  }
)

;; Track beneficiary list per vault
(define-map vault-beneficiary-list
  { vault-owner: principal, index: uint }
  { beneficiary: principal }
)

;; Track total allocated shares per vault
(define-map vault-allocated-shares
  { vault-owner: principal }
  { total-shares: uint }
)

;; Read-only functions

(define-read-only (get-vault-info (owner principal))
  (map-get? vaults { owner: owner })
)

(define-read-only (get-beneficiary-allocation (vault-owner principal) (beneficiary principal))
  (map-get? beneficiaries { vault-owner: vault-owner, beneficiary: beneficiary })
)

(define-read-only (get-vault-beneficiary-at-index (vault-owner principal) (index uint))
  (map-get? vault-beneficiary-list { vault-owner: vault-owner, index: index })
)

(define-read-only (get-allocated-shares (vault-owner principal))
  (default-to { total-shares: u0 } (map-get? vault-allocated-shares { vault-owner: vault-owner }))
)

(define-read-only (get-total-vaults-created)
  (var-get total-vaults-created)
)

(define-read-only (calculate-beneficiary-amount (vault-owner principal) (beneficiary principal))
  (let
    (
      (vault-data (unwrap! (get-vault-info vault-owner) (err u0)))
      (beneficiary-data (unwrap! (get-beneficiary-allocation vault-owner beneficiary) (err u0)))
      (vault-balance (get balance vault-data))
      (share-pct (get share-percentage beneficiary-data))
    )
    (ok (/ (* vault-balance share-pct) TOTAL_SHARES))
  )
)

(define-read-only (is-vault-activatable (vault-owner principal))
  (match (get-vault-info vault-owner)
    vault-data
    (let
      (
        (status (get status vault-data))
        (last-heartbeat (get last-heartbeat vault-data))
        (threshold (get inactivity-threshold vault-data))
        (blocks-inactive (- stacks-block-height last-heartbeat))
      )
      (ok (and
        (is-eq status STATUS_ACTIVE)
        (>= blocks-inactive threshold)
      ))
    )
    (err ERR_VAULT_NOT_FOUND)
  )
)

(define-read-only (get-vault-status-summary (vault-owner principal))
  (match (get-vault-info vault-owner)
    vault-data
    (ok {
      owner: vault-owner,
      balance: (get balance vault-data),
      status: (get status vault-data),
      last-heartbeat: (get last-heartbeat vault-data),
      blocks-since-heartbeat: (- stacks-block-height (get last-heartbeat vault-data)),
      inactivity-threshold: (get inactivity-threshold vault-data),
      total-beneficiaries: (get total-beneficiaries vault-data),
      allocated-shares: (get total-shares (get-allocated-shares vault-owner))
    })
    (err ERR_VAULT_NOT_FOUND)
  )
)

;; Private functions

(define-private (validate-share-allocation (vault-owner principal) (new-share uint))
  (let
    (
      (current-total (get total-shares (get-allocated-shares vault-owner)))
      (new-total (+ current-total new-share))
    )
    (and
      (>= new-share MIN_SHARE)
      (<= new-total TOTAL_SHARES)
    )
  )
)

(define-private (update-allocated-shares (vault-owner principal) (share-delta int))
  (begin
    (let
      (
        (current (get total-shares (get-allocated-shares vault-owner)))
        (new-total (if (< share-delta 0)
                      (- current (to-uint (- 0 share-delta)))
                      (+ current (to-uint share-delta))))
      )
      (map-set vault-allocated-shares
        { vault-owner: vault-owner }
        { total-shares: new-total }
      )
    )
    true
  )
)

;; Public functions

(define-public (create-vault (inactivity-threshold uint) (grace-period uint))
  (let
    (
      (vault-owner tx-sender)
    )
    ;; Validations
    (asserts! (is-none (get-vault-info vault-owner)) ERR_VAULT_EXISTS)
    (asserts! (>= inactivity-threshold MIN_INACTIVITY_THRESHOLD) ERR_INVALID_THRESHOLD)
    (asserts! (>= grace-period MIN_GRACE_PERIOD) ERR_INVALID_THRESHOLD)
    
    ;; Create vault
    (map-set vaults
      { owner: vault-owner }
      {
        balance: u0,
        status: STATUS_ACTIVE,
        last-heartbeat: stacks-block-height,
        inactivity-threshold: inactivity-threshold,
        grace-period: grace-period,
        activation-block: u0,
        total-beneficiaries: u0,
        created-at: stacks-block-height
      }
    )
    
    ;; Initialize allocated shares
    (map-set vault-allocated-shares
      { vault-owner: vault-owner }
      { total-shares: u0 }
    )
    
    ;; Increment counter
    (var-set total-vaults-created (+ (var-get total-vaults-created) u1))
    
    (ok true)
  )
)

(define-public (deposit-assets (amount uint))
  (let
    (
      (vault-owner tx-sender)
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (current-balance (get balance vault-data))
      (vault-status (get status vault-data))
    )
    ;; Validations
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (is-eq vault-status STATUS_ACTIVE) ERR_VAULT_NOT_ACTIVE)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update vault balance
    (map-set vaults
      { owner: vault-owner }
      (merge vault-data { balance: (+ current-balance amount) })
    )
    
    (ok true)
  )
)

(define-public (add-beneficiary (beneficiary principal) (share-percentage uint) (priority uint))
  (let
    (
      (vault-owner tx-sender)
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
      (current-total-beneficiaries (get total-beneficiaries vault-data))
      (beneficiary-key { vault-owner: vault-owner, beneficiary: beneficiary })
    )
    ;; Validations
    (asserts! (is-eq vault-status STATUS_ACTIVE) ERR_VAULT_NOT_ACTIVE)
    (asserts! (is-none (map-get? beneficiaries beneficiary-key)) ERR_BENEFICIARY_EXISTS)
    (asserts! (< current-total-beneficiaries MAX_BENEFICIARIES) ERR_TOO_MANY_BENEFICIARIES)
    (asserts! (validate-share-allocation vault-owner share-percentage) ERR_INVALID_SHARE)
    (asserts! (> priority u0) ERR_INVALID_SHARE)
    
    ;; Add beneficiary
    (map-set beneficiaries
      beneficiary-key
      {
        share-percentage: share-percentage,
        priority: priority,
        claimed: false,
        added-at: stacks-block-height
      }
    )
    
    ;; Add to beneficiary list
    (map-set vault-beneficiary-list
      { vault-owner: vault-owner, index: current-total-beneficiaries }
      { beneficiary: beneficiary }
    )
    
    ;; Update vault beneficiary count
    (map-set vaults
      { owner: vault-owner }
      (merge vault-data { total-beneficiaries: (+ current-total-beneficiaries u1) })
    )
    
    ;; Update allocated shares
    (update-allocated-shares vault-owner (to-int share-percentage))
    
    (ok true)
  )
)

(define-public (remove-beneficiary (beneficiary principal))
  (let
    (
      (vault-owner tx-sender)
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
      (beneficiary-key { vault-owner: vault-owner, beneficiary: beneficiary })
      (beneficiary-data (unwrap! (map-get? beneficiaries beneficiary-key) ERR_BENEFICIARY_NOT_FOUND))
      (share-pct (get share-percentage beneficiary-data))
    )
    ;; Validations
    (asserts! (is-eq vault-status STATUS_ACTIVE) ERR_VAULT_NOT_ACTIVE)
    
    ;; Remove beneficiary
    (map-delete beneficiaries beneficiary-key)
    
    ;; Update allocated shares
    (update-allocated-shares vault-owner (- 0 (to-int share-pct)))
    
    (ok true)
  )
)

(define-public (update-beneficiary-share (beneficiary principal) (new-share-percentage uint))
  (let
    (
      (vault-owner tx-sender)
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
      (beneficiary-key { vault-owner: vault-owner, beneficiary: beneficiary })
      (beneficiary-data (unwrap! (map-get? beneficiaries beneficiary-key) ERR_BENEFICIARY_NOT_FOUND))
      (old-share (get share-percentage beneficiary-data))
      (share-difference (to-int (if (>= new-share-percentage old-share)
                                    (- new-share-percentage old-share)
                                    (- old-share new-share-percentage))))
      (is-increase (>= new-share-percentage old-share))
    )
    ;; Validations
    (asserts! (is-eq vault-status STATUS_ACTIVE) ERR_VAULT_NOT_ACTIVE)
    (asserts! (>= new-share-percentage MIN_SHARE) ERR_INVALID_SHARE)
    
    ;; Validate new allocation
    (if is-increase
      (asserts! (validate-share-allocation vault-owner (- new-share-percentage old-share)) ERR_SHARES_EXCEED_LIMIT)
      true
    )
    
    ;; Update beneficiary
    (map-set beneficiaries
      beneficiary-key
      (merge beneficiary-data { share-percentage: new-share-percentage })
    )
    
    ;; Update allocated shares
    (update-allocated-shares vault-owner (if is-increase share-difference (- 0 share-difference)))
    
    (ok true)
  )
)

(define-public (record-heartbeat)
  (let
    (
      (vault-owner tx-sender)
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
    )
    ;; Validations
    (asserts! (or (is-eq vault-status STATUS_ACTIVE) (is-eq vault-status STATUS_PENDING)) ERR_VAULT_ALREADY_ACTIVATED)
    
    ;; Update heartbeat and reset to active if pending
    (map-set vaults
      { owner: vault-owner }
      (merge vault-data {
        last-heartbeat: stacks-block-height,
        status: STATUS_ACTIVE,
        activation-block: u0
      })
    )
    
    (ok true)
  )
)

(define-public (initiate-activation (vault-owner principal))
  (let
    (
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
      (last-heartbeat (get last-heartbeat vault-data))
      (threshold (get inactivity-threshold vault-data))
      (blocks-inactive (- stacks-block-height last-heartbeat))
    )
    ;; Validations
    (asserts! (is-eq vault-status STATUS_ACTIVE) ERR_VAULT_NOT_ACTIVE)
    (asserts! (>= blocks-inactive threshold) ERR_NOT_ELIGIBLE)
    
    ;; Set to pending activation
    (map-set vaults
      { owner: vault-owner }
      (merge vault-data {
        status: STATUS_PENDING,
        activation-block: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (finalize-activation (vault-owner principal))
  (let
    (
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
      (activation-block (get activation-block vault-data))
      (grace-period (get grace-period vault-data))
      (blocks-since-pending (- stacks-block-height activation-block))
    )
    ;; Validations
    (asserts! (is-eq vault-status STATUS_PENDING) ERR_ACTIVATION_NOT_PENDING)
    (asserts! (>= blocks-since-pending grace-period) ERR_GRACE_PERIOD_ACTIVE)
    
    ;; Activate vault
    (map-set vaults
      { owner: vault-owner }
      (merge vault-data { status: STATUS_ACTIVATED })
    )
    
    (ok true)
  )
)

(define-public (cancel-activation)
  (let
    (
      (vault-owner tx-sender)
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
    )
    ;; Validations
    (asserts! (is-eq vault-status STATUS_PENDING) ERR_ACTIVATION_NOT_PENDING)
    
    ;; Cancel and return to active
    (map-set vaults
      { owner: vault-owner }
      (merge vault-data {
        status: STATUS_ACTIVE,
        activation-block: u0,
        last-heartbeat: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (claim-inheritance (vault-owner principal))
  (let
    (
      (claimer tx-sender)
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
      (vault-balance (get balance vault-data))
      (beneficiary-key { vault-owner: vault-owner, beneficiary: claimer })
      (beneficiary-data (unwrap! (map-get? beneficiaries beneficiary-key) ERR_BENEFICIARY_NOT_FOUND))
      (already-claimed (get claimed beneficiary-data))
      (share-pct (get share-percentage beneficiary-data))
      (claim-amount (/ (* vault-balance share-pct) TOTAL_SHARES))
    )
    ;; Validations
    (asserts! (is-eq vault-status STATUS_ACTIVATED) ERR_VAULT_NOT_ACTIVE)
    (asserts! (not already-claimed) ERR_ALREADY_CLAIMED)
    (asserts! (> claim-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= vault-balance claim-amount) ERR_INSUFFICIENT_BALANCE)
    
    ;; Mark as claimed
    (map-set beneficiaries
      beneficiary-key
      (merge beneficiary-data { claimed: true })
    )
    
    ;; Transfer inheritance
    (try! (as-contract (stx-transfer? claim-amount tx-sender claimer)))
    
    ;; Update vault balance
    (map-set vaults
      { owner: vault-owner }
      (merge vault-data { balance: (- vault-balance claim-amount) })
    )
    
    (ok claim-amount)
  )
)

(define-public (withdraw-assets (amount uint))
  (let
    (
      (vault-owner tx-sender)
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
      (vault-balance (get balance vault-data))
    )
    ;; Validations
    (asserts! (is-eq vault-status STATUS_ACTIVE) ERR_VAULT_NOT_ACTIVE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= vault-balance amount) ERR_INSUFFICIENT_BALANCE)
    
    ;; Transfer back to owner
    (try! (as-contract (stx-transfer? amount tx-sender vault-owner)))
    
    ;; Update vault balance
    (map-set vaults
      { owner: vault-owner }
      (merge vault-data { balance: (- vault-balance amount) })
    )
    
    (ok true)
  )
)

(define-public (emergency-withdraw)
  (let
    (
      (vault-owner tx-sender)
      (vault-data (unwrap! (get-vault-info vault-owner) ERR_VAULT_NOT_FOUND))
      (vault-status (get status vault-data))
      (vault-balance (get balance vault-data))
    )
    ;; Validations
    (asserts! (is-eq vault-status STATUS_ACTIVE) ERR_VAULT_NOT_ACTIVE)
    (asserts! (> vault-balance u0) ERR_INSUFFICIENT_BALANCE)
    
    ;; Transfer all back to owner
    (try! (as-contract (stx-transfer? vault-balance tx-sender vault-owner)))
    
    ;; Update vault
    (map-set vaults
      { owner: vault-owner }
      (merge vault-data { balance: u0 })
    )
    
    (ok vault-balance)
  )
)

;; title: inheritance-vault
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

