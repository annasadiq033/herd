;; livestock-registry.clar
;; NFT-based cattle identification and ownership registry system

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_CATTLE_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_REGISTERED (err u102))
(define-constant ERR_INVALID_INPUT (err u103))
(define-constant ERR_NOT_OWNER (err u104))
(define-constant ERR_CANNOT_TRANSFER_TO_SELF (err u105))
(define-constant ERR_INVALID_HEALTH_RECORD (err u106))
(define-constant ERR_INVALID_BREEDING_RECORD (err u107))

;; NFT definition
(define-non-fungible-token livestock-nft uint)

;; data structures
(define-map cattle-registry
  uint
  {
    breed: (string-ascii 50),
    gender: (string-ascii 10),
    birth-date: uint,
    color: (string-ascii 30),
    weight: uint,
    origin: (string-ascii 100),
    description: (string-ascii 200),
    registered-date: uint,
    registrar: principal,
    status: (string-ascii 20)
  }
)

(define-map breeding-records
  uint
  {
    sire-id: (optional uint),
    dam-id: (optional uint),
    offspring-count: uint,
    breeding-notes: (string-ascii 300),
    last-breeding-date: (optional uint)
  }
)

(define-map health-records
  { cattle-id: uint, record-id: uint }
  {
    record-type: (string-ascii 50),
    description: (string-ascii 300),
    veterinarian: principal,
    treatment-date: uint,
    next-due-date: (optional uint),
    medication: (string-ascii 100),
    notes: (string-ascii 200)
  }
)

(define-map ownership-history
  { cattle-id: uint, transfer-id: uint }
  {
    previous-owner: principal,
    new-owner: principal,
    transfer-date: uint,
    transfer-reason: (string-ascii 200),
    price: (optional uint)
  }
)

(define-map authorized-registrars principal bool)
(define-map veterinary-access principal bool)

;; data vars
(define-data-var last-cattle-id uint u0)
(define-data-var last-health-record-id uint u0)
(define-data-var last-transfer-id uint u0)
(define-data-var registry-fee uint u1000000) ;; 1 STX in microSTX
(define-data-var total-registered uint u0)

;; private functions
(define-private (is-valid-string (str (string-ascii 300)))
  (> (len str) u0)
)

(define-private (is-authorized-registrar (registrar principal))
  (or 
    (is-eq registrar CONTRACT_OWNER)
    (default-to false (map-get? authorized-registrars registrar))
  )
)

(define-private (is-veterinarian (vet principal))
  (or
    (is-eq vet CONTRACT_OWNER)
    (default-to false (map-get? veterinary-access vet))
  )
)

(define-private (increment-cattle-id)
  (let ((current-id (var-get last-cattle-id)))
    (var-set last-cattle-id (+ current-id u1))
    (+ current-id u1)
  )
)

(define-private (increment-health-record-id)
  (let ((current-id (var-get last-health-record-id)))
    (var-set last-health-record-id (+ current-id u1))
    (+ current-id u1)
  )
)

(define-private (increment-transfer-id)
  (let ((current-id (var-get last-transfer-id)))
    (var-set last-transfer-id (+ current-id u1))
    (+ current-id u1)
  )
)

;; public functions

;; Administrative functions
(define-public (authorize-registrar (registrar principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set authorized-registrars registrar true)
    (ok true)
  )
)

(define-public (revoke-registrar (registrar principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-delete authorized-registrars registrar)
    (ok true)
  )
)

(define-public (authorize-veterinarian (vet principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set veterinary-access vet true)
    (ok true)
  )
)

(define-public (revoke-veterinarian (vet principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-delete veterinary-access vet)
    (ok true)
  )
)

(define-public (set-registry-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set registry-fee new-fee)
    (ok true)
  )
)

;; Core registration functions
(define-public (register-cattle 
    (breed (string-ascii 50))
    (gender (string-ascii 10))
    (birth-date uint)
    (color (string-ascii 30))
    (weight uint)
    (origin (string-ascii 100))
    (description (string-ascii 200))
    (owner principal)
  )
  (let 
    (
      (cattle-id (increment-cattle-id))
      (current-time stacks-block-height)
    )
    (asserts! (is-authorized-registrar tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-string breed) ERR_INVALID_INPUT)
    (asserts! (is-valid-string gender) ERR_INVALID_INPUT)
    (asserts! (is-valid-string color) ERR_INVALID_INPUT)
    (asserts! (> weight u0) ERR_INVALID_INPUT)
    (asserts! (> birth-date u0) ERR_INVALID_INPUT)
    
    (try! (nft-mint? livestock-nft cattle-id owner))
    
    (map-set cattle-registry cattle-id {
      breed: breed,
      gender: gender,
      birth-date: birth-date,
      color: color,
      weight: weight,
      origin: origin,
      description: description,
      registered-date: current-time,
      registrar: tx-sender,
      status: "active"
    })
    
    (map-set breeding-records cattle-id {
      sire-id: none,
      dam-id: none,
      offspring-count: u0,
      breeding-notes: "",
      last-breeding-date: none
    })
    
    (var-set total-registered (+ (var-get total-registered) u1))
    (ok cattle-id)
  )
)

(define-public (transfer-ownership (cattle-id uint) (new-owner principal))
  (let 
    (
      (current-owner (unwrap! (nft-get-owner? livestock-nft cattle-id) ERR_CATTLE_NOT_FOUND))
      (transfer-id (increment-transfer-id))
      (current-time stacks-block-height)
    )
    (asserts! (is-eq tx-sender current-owner) ERR_NOT_OWNER)
    (asserts! (not (is-eq current-owner new-owner)) ERR_CANNOT_TRANSFER_TO_SELF)
    
    (try! (nft-transfer? livestock-nft cattle-id current-owner new-owner))
    
    (map-set ownership-history { cattle-id: cattle-id, transfer-id: transfer-id } {
      previous-owner: current-owner,
      new-owner: new-owner,
      transfer-date: current-time,
      transfer-reason: "ownership transfer",
      price: none
    })
    
    (ok transfer-id)
  )
)

(define-public (transfer-with-sale (cattle-id uint) (new-owner principal) (price uint) (reason (string-ascii 200)))
  (let 
    (
      (current-owner (unwrap! (nft-get-owner? livestock-nft cattle-id) ERR_CATTLE_NOT_FOUND))
      (transfer-id (increment-transfer-id))
      (current-time stacks-block-height)
    )
    (asserts! (is-eq tx-sender current-owner) ERR_NOT_OWNER)
    (asserts! (not (is-eq current-owner new-owner)) ERR_CANNOT_TRANSFER_TO_SELF)
    (asserts! (> price u0) ERR_INVALID_INPUT)
    
    (try! (nft-transfer? livestock-nft cattle-id current-owner new-owner))
    
    (map-set ownership-history { cattle-id: cattle-id, transfer-id: transfer-id } {
      previous-owner: current-owner,
      new-owner: new-owner,
      transfer-date: current-time,
      transfer-reason: reason,
      price: (some price)
    })
    
    (ok transfer-id)
  )
)

;; Health record management
(define-public (add-health-record 
    (cattle-id uint)
    (record-type (string-ascii 50))
    (description (string-ascii 300))
    (medication (string-ascii 100))
    (next-due-date (optional uint))
    (notes (string-ascii 200))
  )
  (let 
    (
      (record-id (increment-health-record-id))
      (current-time stacks-block-height)
    )
    (asserts! (is-some (map-get? cattle-registry cattle-id)) ERR_CATTLE_NOT_FOUND)
    (asserts! (is-veterinarian tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-string record-type) ERR_INVALID_INPUT)
    (asserts! (is-valid-string description) ERR_INVALID_INPUT)
    
    (map-set health-records { cattle-id: cattle-id, record-id: record-id } {
      record-type: record-type,
      description: description,
      veterinarian: tx-sender,
      treatment-date: current-time,
      next-due-date: next-due-date,
      medication: medication,
      notes: notes
    })
    
    (ok record-id)
  )
)

;; Breeding record management
(define-public (update-breeding-record 
    (cattle-id uint)
    (sire-id (optional uint))
    (dam-id (optional uint))
    (breeding-notes (string-ascii 300))
  )
  (let 
    (
      (cattle-data (unwrap! (map-get? cattle-registry cattle-id) ERR_CATTLE_NOT_FOUND))
      (owner (unwrap! (nft-get-owner? livestock-nft cattle-id) ERR_CATTLE_NOT_FOUND))
      (current-time stacks-block-height)
    )
    (asserts! (or (is-eq tx-sender owner) (is-authorized-registrar tx-sender)) ERR_NOT_AUTHORIZED)
    
    (map-set breeding-records cattle-id {
      sire-id: sire-id,
      dam-id: dam-id,
      offspring-count: (get offspring-count (default-to { sire-id: none, dam-id: none, offspring-count: u0, breeding-notes: "", last-breeding-date: none } (map-get? breeding-records cattle-id))),
      breeding-notes: breeding-notes,
      last-breeding-date: (some current-time)
    })
    
    (ok true)
  )
)

(define-public (record-offspring (parent-id uint))
  (let 
    (
      (cattle-data (unwrap! (map-get? cattle-registry parent-id) ERR_CATTLE_NOT_FOUND))
      (owner (unwrap! (nft-get-owner? livestock-nft parent-id) ERR_CATTLE_NOT_FOUND))
      (breeding-data (default-to { sire-id: none, dam-id: none, offspring-count: u0, breeding-notes: "", last-breeding-date: none } (map-get? breeding-records parent-id)))
    )
    (asserts! (or (is-eq tx-sender owner) (is-authorized-registrar tx-sender)) ERR_NOT_AUTHORIZED)
    
    (map-set breeding-records parent-id {
      sire-id: (get sire-id breeding-data),
      dam-id: (get dam-id breeding-data),
      offspring-count: (+ (get offspring-count breeding-data) u1),
      breeding-notes: (get breeding-notes breeding-data),
      last-breeding-date: (get last-breeding-date breeding-data)
    })
    
    (ok true)
  )
)

;; Status management
(define-public (update-cattle-status (cattle-id uint) (new-status (string-ascii 20)))
  (let 
    (
      (cattle-data (unwrap! (map-get? cattle-registry cattle-id) ERR_CATTLE_NOT_FOUND))
      (owner (unwrap! (nft-get-owner? livestock-nft cattle-id) ERR_CATTLE_NOT_FOUND))
    )
    (asserts! (or (is-eq tx-sender owner) (is-authorized-registrar tx-sender)) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-string new-status) ERR_INVALID_INPUT)
    
    (map-set cattle-registry cattle-id (merge cattle-data { status: new-status }))
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-cattle-info (cattle-id uint))
  (map-get? cattle-registry cattle-id)
)

(define-read-only (get-cattle-owner (cattle-id uint))
  (nft-get-owner? livestock-nft cattle-id)
)

(define-read-only (get-breeding-record (cattle-id uint))
  (map-get? breeding-records cattle-id)
)

(define-read-only (get-health-record (cattle-id uint) (record-id uint))
  (map-get? health-records { cattle-id: cattle-id, record-id: record-id })
)

(define-read-only (get-ownership-history (cattle-id uint) (transfer-id uint))
  (map-get? ownership-history { cattle-id: cattle-id, transfer-id: transfer-id })
)

(define-read-only (get-total-registered)
  (var-get total-registered)
)

(define-read-only (get-registry-fee)
  (var-get registry-fee)
)

(define-read-only (is-authorized-registrar-check (registrar principal))
  (is-authorized-registrar registrar)
)

(define-read-only (is-veterinarian-check (vet principal))
  (is-veterinarian vet)
)

(define-read-only (get-last-cattle-id)
  (var-get last-cattle-id)
)
