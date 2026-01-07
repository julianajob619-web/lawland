;; LawLand - Blockchain Real Estate Legal Registry
;; A decentralized system for verifying property ownership and legal contract authenticity

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-property-not-found (err u102))
(define-constant err-property-exists (err u103))
(define-constant err-not-property-owner (err u104))
(define-constant err-invalid-transfer (err u105))
(define-constant err-contract-not-found (err u106))
(define-constant err-contract-exists (err u107))
(define-constant err-invalid-status (err u108))
(define-constant err-document-mismatch (err u109))
(define-constant err-lien-not-found (err u110))
(define-constant err-lien-exists (err u111))
(define-constant err-invalid-property-id (err u112))
(define-constant err-invalid-contract-id (err u113))

;; Data Variables
(define-data-var property-id-nonce uint u0)
(define-data-var contract-id-nonce uint u0)
(define-data-var lien-id-nonce uint u0)
(define-data-var registry-initialized bool false)

;; Property structure
(define-map properties
  { property-id: uint }
  {
    owner: principal,
    property-address: (string-ascii 256),
    property-type: (string-ascii 64),
    valuation: uint,
    registration-date: uint,
    last-transfer-date: uint,
    square-footage: uint,
    jurisdiction: (string-ascii 128),
    is-active: bool,
    document-hash: (buff 32)
  }
)

;; Legal contracts storage
(define-map legal-contracts
  { contract-id: uint }
  {
    property-id: uint,
    contract-type: (string-ascii 64),
    contract-hash: (buff 32),
    primary-party: principal,
    secondary-party: principal,
    contract-date: uint,
    expiry-date: uint,
    contract-value: uint,
    status: (string-ascii 32),
    is-verified: bool
  }
)

;; Ownership history tracking
(define-map ownership-history
  { property-id: uint, transfer-index: uint }
  {
    previous-owner: principal,
    new-owner: principal,
    transfer-date: uint,
    sale-price: uint,
    contract-id: uint
  }
)

;; Property liens and encumbrances
(define-map property-liens
  { lien-id: uint }
  {
    property-id: uint,
    lien-holder: principal,
    lien-amount: uint,
    lien-type: (string-ascii 64),
    registration-date: uint,
    is-active: bool
  }
)

;; Document verification registry
(define-map document-registry
  { document-hash: (buff 32) }
  {
    property-id: uint,
    document-type: (string-ascii 64),
    registration-date: uint,
    registered-by: principal,
    is-valid: bool
  }
)

;; Authorized verifiers
(define-map authorized-verifiers
  { verifier: principal }
  { is-authorized: bool }
)

;; Property transfer counter
(define-map property-transfer-count
  { property-id: uint }
  { count: uint }
)

;; Contract associations with properties
(define-map property-contract-list
  { property-id: uint, contract-index: uint }
  { contract-id: uint }
)

(define-map property-contract-count
  { property-id: uint }
  { count: uint }
)

;; Initialize registry
(define-public (initialize-registry)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (var-get registry-initialized) false) err-not-authorized)
    (var-set registry-initialized true)
    (ok true)
  )
)

;; Set authorized verifier
(define-public (set-authorized-verifier (verifier principal) (authorized bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-verifiers { verifier: verifier } { is-authorized: authorized }))
  )
)

;; Register new property
(define-public (register-property 
    (property-address (string-ascii 256))
    (property-type (string-ascii 64))
    (valuation uint)
    (square-footage uint)
    (jurisdiction (string-ascii 128))
    (document-hash (buff 32)))
  (let
    (
      (new-property-id (+ (var-get property-id-nonce) u1))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized-verifier tx-sender)) err-not-authorized)
    (asserts! (> valuation u0) err-invalid-property-id)
    
    (map-set properties
      { property-id: new-property-id }
      {
        owner: tx-sender,
        property-address: property-address,
        property-type: property-type,
        valuation: valuation,
        registration-date: stacks-block-height,
        last-transfer-date: stacks-block-height,
        square-footage: square-footage,
        jurisdiction: jurisdiction,
        is-active: true,
        document-hash: document-hash
      }
    )
    
    (map-set property-transfer-count
      { property-id: new-property-id }
      { count: u0 }
    )
    
    (map-set property-contract-count
      { property-id: new-property-id }
      { count: u0 }
    )
    
    (map-set document-registry
      { document-hash: document-hash }
      {
        property-id: new-property-id,
        document-type: "property-deed",
        registration-date: stacks-block-height,
        registered-by: tx-sender,
        is-valid: true
      }
    )
    
    (var-set property-id-nonce new-property-id)
    (ok new-property-id)
  )
)

;; Transfer property ownership
(define-public (transfer-ownership 
    (property-id uint)
    (new-owner principal)
    (sale-price uint)
    (contract-id uint))
  (let
    (
      (property (unwrap! (map-get? properties { property-id: property-id }) err-property-not-found))
      (transfer-count-data (unwrap! (map-get? property-transfer-count { property-id: property-id }) err-property-not-found))
      (current-count (get count transfer-count-data))
      (new-count (+ current-count u1))
    )
    (asserts! (is-eq tx-sender (get owner property)) err-not-property-owner)
    (asserts! (get is-active property) err-invalid-transfer)
    (asserts! (not (is-eq tx-sender new-owner)) err-invalid-transfer)
    
    (map-set ownership-history
      { property-id: property-id, transfer-index: new-count }
      {
        previous-owner: tx-sender,
        new-owner: new-owner,
        transfer-date: stacks-block-height,
        sale-price: sale-price,
        contract-id: contract-id
      }
    )
    
    (map-set properties
      { property-id: property-id }
      (merge property { 
        owner: new-owner, 
        last-transfer-date: stacks-block-height 
      })
    )
    
    (map-set property-transfer-count
      { property-id: property-id }
      { count: new-count }
    )
    
    (ok true)
  )
)

;; Register legal contract
(define-public (register-legal-contract
    (property-id uint)
    (contract-type (string-ascii 64))
    (contract-hash (buff 32))
    (secondary-party principal)
    (expiry-date uint)
    (contract-value uint))
  (let
    (
      (new-contract-id (+ (var-get contract-id-nonce) u1))
      (property (unwrap! (map-get? properties { property-id: property-id }) err-property-not-found))
      (contract-count-data (unwrap! (map-get? property-contract-count { property-id: property-id }) err-property-not-found))
      (current-count (get count contract-count-data))
      (new-count (+ current-count u1))
    )
    (asserts! (or (is-eq tx-sender (get owner property)) (is-authorized-verifier tx-sender)) err-not-authorized)
    
    (map-set legal-contracts
      { contract-id: new-contract-id }
      {
        property-id: property-id,
        contract-type: contract-type,
        contract-hash: contract-hash,
        primary-party: tx-sender,
        secondary-party: secondary-party,
        contract-date: stacks-block-height,
        expiry-date: expiry-date,
        contract-value: contract-value,
        status: "active",
        is-verified: true
      }
    )
    
    (map-set property-contract-list
      { property-id: property-id, contract-index: new-count }
      { contract-id: new-contract-id }
    )
    
    (map-set property-contract-count
      { property-id: property-id }
      { count: new-count }
    )
    
    (map-set document-registry
      { document-hash: contract-hash }
      {
        property-id: property-id,
        document-type: contract-type,
        registration-date: stacks-block-height,
        registered-by: tx-sender,
        is-valid: true
      }
    )
    
    (var-set contract-id-nonce new-contract-id)
    (ok new-contract-id)
  )
)

;; Update contract status
(define-public (update-contract-status (contract-id uint) (new-status (string-ascii 32)))
  (let
    (
      (contract (unwrap! (map-get? legal-contracts { contract-id: contract-id }) err-contract-not-found))
    )
    (asserts! (or (is-eq tx-sender (get primary-party contract)) (is-eq tx-sender (get secondary-party contract))) err-not-authorized)
    
    (ok (map-set legal-contracts
      { contract-id: contract-id }
      (merge contract { status: new-status })
    ))
  )
)

;; Register lien on property
(define-public (register-lien
    (property-id uint)
    (lien-amount uint)
    (lien-type (string-ascii 64)))
  (let
    (
      (new-lien-id (+ (var-get lien-id-nonce) u1))
      (property (unwrap! (map-get? properties { property-id: property-id }) err-property-not-found))
    )
    (asserts! (or (is-authorized-verifier tx-sender) (is-eq tx-sender contract-owner)) err-not-authorized)
    
    (map-set property-liens
      { lien-id: new-lien-id }
      {
        property-id: property-id,
        lien-holder: tx-sender,
        lien-amount: lien-amount,
        lien-type: lien-type,
        registration-date: stacks-block-height,
        is-active: true
      }
    )
    
    (var-set lien-id-nonce new-lien-id)
    (ok new-lien-id)
  )
)

;; Release lien
(define-public (release-lien (lien-id uint))
  (let
    (
      (lien (unwrap! (map-get? property-liens { lien-id: lien-id }) err-lien-not-found))
    )
    (asserts! (is-eq tx-sender (get lien-holder lien)) err-not-authorized)
    
    (ok (map-set property-liens
      { lien-id: lien-id }
      (merge lien { is-active: false })
    ))
  )
)

;; Update property valuation
(define-public (update-property-valuation (property-id uint) (new-valuation uint))
  (let
    (
      (property (unwrap! (map-get? properties { property-id: property-id }) err-property-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized-verifier tx-sender)) err-not-authorized)
    
    (ok (map-set properties
      { property-id: property-id }
      (merge property { valuation: new-valuation })
    ))
  )
)

;; Deactivate property
(define-public (deactivate-property (property-id uint))
  (let
    (
      (property (unwrap! (map-get? properties { property-id: property-id }) err-property-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (ok (map-set properties
      { property-id: property-id }
      (merge property { is-active: false })
    ))
  )
)

;; Read-only functions

;; Verify ownership
(define-read-only (verify-ownership (property-id uint) (claimed-owner principal))
  (match (map-get? properties { property-id: property-id })
    property (ok (is-eq (get owner property) claimed-owner))
    err-property-not-found
  )
)

;; Get property details
(define-read-only (get-property-details (property-id uint))
  (ok (map-get? properties { property-id: property-id }))
)

;; Get ownership history
(define-read-only (get-ownership-history (property-id uint) (transfer-index uint))
  (ok (map-get? ownership-history { property-id: property-id, transfer-index: transfer-index }))
)

;; Verify document hash
(define-read-only (verify-document-hash (document-hash (buff 32)) (expected-property-id uint))
  (match (map-get? document-registry { document-hash: document-hash })
    document (ok (and 
      (is-eq (get property-id document) expected-property-id)
      (get is-valid document)
    ))
    (ok false)
  )
)

;; Get contract details
(define-read-only (get-contract-details (contract-id uint))
  (ok (map-get? legal-contracts { contract-id: contract-id }))
)

;; Verify contract authenticity
(define-read-only (verify-contract-authenticity (contract-id uint) (provided-hash (buff 32)))
  (match (map-get? legal-contracts { contract-id: contract-id })
    contract (ok (is-eq (get contract-hash contract) provided-hash))
    err-contract-not-found
  )
)

;; Check if address is authorized verifier
(define-read-only (is-authorized-verifier (verifier principal))
  (default-to false (get is-authorized (map-get? authorized-verifiers { verifier: verifier })))
)

;; Get transfer count for property
(define-read-only (get-transfer-count (property-id uint))
  (ok (map-get? property-transfer-count { property-id: property-id }))
)

;; Get property contract by index
(define-read-only (get-property-contract (property-id uint) (contract-index uint))
  (ok (map-get? property-contract-list { property-id: property-id, contract-index: contract-index }))
)

;; Get property contract count
(define-read-only (get-property-contract-count (property-id uint))
  (ok (map-get? property-contract-count { property-id: property-id }))
)

;; Get lien details
(define-read-only (get-lien-details (lien-id uint))
  (ok (map-get? property-liens { lien-id: lien-id }))
)

;; Check title status (no active liens)
(define-read-only (check-title-status (property-id uint) (lien-id uint))
  (match (map-get? property-liens { lien-id: lien-id })
    lien (if (is-eq (get property-id lien) property-id)
      (ok (not (get is-active lien)))
      (ok true)
    )
    (ok true)
  )
)

;; Get current property nonce
(define-read-only (get-property-nonce)
  (ok (var-get property-id-nonce))
)

;; Get current contract nonce
(define-read-only (get-contract-nonce)
  (ok (var-get contract-id-nonce))
)

;; Get current lien nonce
(define-read-only (get-lien-nonce)
  (ok (var-get lien-id-nonce))
)

;; Check if registry is initialized
(define-read-only (is-registry-initialized)
  (ok (var-get registry-initialized))
)

