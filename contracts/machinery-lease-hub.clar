;; machinery-lease-hub.clar
;;
;; This contract facilitates the leasing of specialized manufacturing equipment.
;; Asset owners can list their machinery, and lessees can enter into lease agreements.
;; The contract manages security deposits, lease terms, and the status of each
;; piece of equipment, acting as a neutral third-party to enforce the agreement terms.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and Error Codes ;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Error Codes
(define-constant ERR_UNAUTHORIZED u400)
(define-constant ERR_ASSET_NOT_FOUND u401)
(define-constant ERR_ASSET_NOT_AVAILABLE u402)
(define-constant ERR_INSUFFICIENT_DEPOSIT u403)
(define-constant ERR_LEASE_NOT_FOUND u404)
(define-constant ERR_NOT_LESSEE u405)
(define-constant ERR_LEASE_NOT_ACTIVE u406)
(define-constant ERR_DEPOSIT_ALREADY_PAID u407)
(define-constant ERR_LEASE_ALREADY_ACTIVE u408)
(define-constant ERR_INVALID_LEASE_TERMS u409)
(define-constant ERR_TRANSFER_FAILED u410)

;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Storage       ;;
;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var last-asset-id uint u0)

;; Map of all machinery assets
(define-map assets uint {
  owner: principal,
  description: (string-ascii 128),
  is-available: bool,
  security-deposit-stx: uint
})

;; Map of active and pending lease agreements
(define-map leases uint {
  lessee: principal,
  lease-start-burn-height: uint,
  lease-end-burn-height: uint,
  is-deposit-paid: bool,
  is-active: bool,
  is-concluded: bool
})

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Private Helper Functions        ;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Check if a user is the owner of an asset
;; Returns true if owner, false otherwise
(define-private (is-asset-owner (asset-id uint) (user principal))
  (let ((asset (map-get? assets asset-id)))
    (match asset
      asset-data (is-eq (get owner asset-data) user)
      false
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public Read-Only Functions ;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Get details for a specific asset
(define-read-only (get-asset-info (asset-id uint))
  (map-get? assets asset-id)
)

;; Get details for a specific lease agreement
(define-read-only (get-lease-info (asset-id uint))
  (map-get? leases asset-id)
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public Transactional Functions ;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; An owner can register a new piece of machinery in the hub.
;; @param description: A string describing the asset.
;; @param security-deposit-stx: The amount of STX required as a security deposit.
(define-public (register-asset (description (string-ascii 128)) (security-deposit-stx uint))
  (let ((asset-id (+ u1 (var-get last-asset-id))))
    (map-set assets asset-id {
      owner: tx-sender,
      description: description,
      is-available: true,
      security-deposit-stx: security-deposit-stx
    })
    (var-set last-asset-id asset-id)
    (ok asset-id)
  )
)

;; A potential lessee initiates a lease agreement for an available asset.
;; @param asset-id: The ID of the asset to lease.
;; @param lease-duration-blocks: The number of burn blocks for the lease period.
(define-public (request-lease (asset-id uint) (lease-duration-blocks uint))
  (let ((asset (unwrap! (map-get? assets asset-id) (err ERR_ASSET_NOT_FOUND))))
    (asserts! (get is-available asset) (err ERR_ASSET_NOT_AVAILABLE))
    (asserts! (> lease-duration-blocks u0) (err ERR_INVALID_LEASE_TERMS))

    ;; Mark asset as unavailable for other leases
    (map-set assets asset-id (merge asset { is-available: false }))

    ;; Create the lease record
    (map-set leases asset-id {
      lessee: tx-sender,
      lease-start-burn-height: u0,
      lease-end-burn-height: (+ burn-block-height lease-duration-blocks),
      is-deposit-paid: false,
      is-active: false,
      is-concluded: false
    })
    (ok true)
  )
)

;; The lessee pays the security deposit, which is held in escrow by the contract.
;; @param asset-id: The ID of the asset for which the deposit is being paid.
(define-public (pay-security-deposit (asset-id uint))
  (let ((asset (unwrap! (map-get? assets asset-id) (err ERR_ASSET_NOT_FOUND)))
        (lease (unwrap! (map-get? leases asset-id) (err ERR_LEASE_NOT_FOUND))))
    (asserts! (is-eq tx-sender (get lessee lease)) (err ERR_NOT_LESSEE))
    (asserts! (not (get is-deposit-paid lease)) (err ERR_DEPOSIT_ALREADY_PAID))

    (let ((deposit-amount (get security-deposit-stx asset)))
      (unwrap! (stx-transfer? deposit-amount tx-sender (as-contract tx-sender)) (err ERR_TRANSFER_FAILED))
      (map-set leases asset-id (merge lease { is-deposit-paid: true }))
      (ok true)
    )
  )
)

;; The asset owner confirms the start of the lease.
;; This officially activates the lease period.
;; @param asset-id: The ID of the asset whose lease is starting.
(define-public (activate-lease (asset-id uint))
  (let ((lease (unwrap! (map-get? leases asset-id) (err ERR_LEASE_NOT_FOUND))))
    (asserts! (is-asset-owner asset-id tx-sender) (err ERR_UNAUTHORIZED))
    (asserts! (get is-deposit-paid lease) (err ERR_INSUFFICIENT_DEPOSIT))
    (asserts! (not (get is-active lease)) (err ERR_LEASE_ALREADY_ACTIVE))

    (let ((updated-lease (merge lease { is-active: true, lease-start-burn-height: burn-block-height })))
      (map-set leases asset-id updated-lease)
      (print { type: "lease-event", event: "lease-activated", asset-id: asset-id })
      (ok true)
    )
  )
)

;; The asset owner concludes the lease and returns the security deposit.
;; This marks the asset as available again.
;; @param asset-id: The ID of the asset whose lease is ending.
(define-public (conclude-lease-and-return-deposit (asset-id uint))
  (let ((asset (unwrap! (map-get? assets asset-id) (err ERR_ASSET_NOT_FOUND)))
        (lease (unwrap! (map-get? leases asset-id) (err ERR_LEASE_NOT_FOUND))))
    (asserts! (is-asset-owner asset-id tx-sender) (err ERR_UNAUTHORIZED))
    (asserts! (get is-active lease) (err ERR_LEASE_NOT_ACTIVE))

    ;; Return the security deposit from the contract to the lessee
    (unwrap! (as-contract (stx-transfer? (get security-deposit-stx asset) (as-contract tx-sender) (get lessee lease))) (err ERR_TRANSFER_FAILED))

    ;; Update lease status
    (map-set leases asset-id (merge lease { is-active: false, is-concluded: true }))
    ;; Make asset available again
    (map-set assets asset-id (merge asset { is-available: true }))

    (print { type: "lease-event", event: "lease-concluded", asset-id: asset-id })
    (ok true)
  )
)