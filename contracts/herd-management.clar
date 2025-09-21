;; herd-management.clar
;; Collective herd operations and livestock group management system

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_HERD_NOT_FOUND (err u201))
(define-constant ERR_CATTLE_NOT_FOUND (err u202))
(define-constant ERR_CATTLE_ALREADY_IN_HERD (err u203))
(define-constant ERR_CATTLE_NOT_IN_HERD (err u204))
(define-constant ERR_INVALID_INPUT (err u205))
(define-constant ERR_NOT_HERD_MANAGER (err u206))
(define-constant ERR_HERD_ALREADY_EXISTS (err u207))
(define-constant ERR_INVALID_LOCATION (err u208))
(define-constant ERR_INVALID_DATE (err u209))
(define-constant ERR_VACCINATION_EXISTS (err u210))

;; data structures
(define-map herd-registry
  uint
  {
    name: (string-ascii 100),
    description: (string-ascii 300),
    location: (string-ascii 200),
    manager: principal,
    created-date: uint,
    status: (string-ascii 20),
    cattle-count: uint,
    max-capacity: uint,
    herd-type: (string-ascii 50)
  }
)

(define-map herd-members
  { herd-id: uint, cattle-id: uint }
  {
    joined-date: uint,
    role: (string-ascii 30),
    notes: (string-ascii 200)
  }
)

(define-map location-history
  { cattle-id: uint, move-id: uint }
  {
    from-herd: (optional uint),
    to-herd: uint,
    from-location: (string-ascii 200),
    to-location: (string-ascii 200),
    move-date: uint,
    reason: (string-ascii 200),
    authorized-by: principal
  }
)

(define-map vaccination-schedules
  { herd-id: uint, vaccine-id: uint }
  {
    vaccine-name: (string-ascii 100),
    description: (string-ascii 300),
    due-date: uint,
    veterinarian: principal,
    batch-number: (string-ascii 50),
    administered-date: (optional uint),
    next-due-date: (optional uint),
    status: (string-ascii 20)
  }
)

(define-map individual-vaccinations
  { cattle-id: uint, vaccination-id: uint }
  {
    vaccine-id: uint,
    herd-id: uint,
    administered-date: uint,
    veterinarian: principal,
    reaction: (string-ascii 200),
    effectiveness: (string-ascii 50)
  }
)

(define-map feeding-schedules
  uint
  {
    herd-id: uint,
    feed-type: (string-ascii 100),
    quantity-per-animal: uint,
    frequency: (string-ascii 50),
    feeding-times: (string-ascii 200),
    nutrition-notes: (string-ascii 300),
    created-by: principal,
    active: bool
  }
)

(define-map performance-tracking
  { cattle-id: uint, record-id: uint }
  {
    record-date: uint,
    weight: (optional uint),
    milk-production: (optional uint),
    health-score: uint,
    breeding-condition: (string-ascii 50),
    notes: (string-ascii 300),
    recorded-by: principal
  }
)

(define-map herd-managers principal bool)
(define-map authorized-veterinarians principal bool)

;; data vars
(define-data-var last-herd-id uint u0)
(define-data-var last-move-id uint u0)
(define-data-var last-vaccine-id uint u0)
(define-data-var last-vaccination-id uint u0)
(define-data-var last-feeding-schedule-id uint u0)
(define-data-var last-performance-record-id uint u0)
(define-data-var total-herds uint u0)

;; private functions
(define-private (is-valid-string (str (string-ascii 300)))
  (> (len str) u0)
)

(define-private (is-herd-manager (manager principal))
  (or 
    (is-eq manager CONTRACT_OWNER)
    (default-to false (map-get? herd-managers manager))
  )
)

(define-private (is-authorized-veterinarian (vet principal))
  (or
    (is-eq vet CONTRACT_OWNER)
    (default-to false (map-get? authorized-veterinarians vet))
  )
)

(define-private (is-herd-manager-for-herd (herd-id uint) (manager principal))
  (match (map-get? herd-registry herd-id)
    herd-data (or (is-eq (get manager herd-data) manager) (is-eq manager CONTRACT_OWNER))
    false
  )
)

(define-private (increment-herd-id)
  (let ((current-id (var-get last-herd-id)))
    (var-set last-herd-id (+ current-id u1))
    (+ current-id u1)
  )
)

(define-private (increment-move-id)
  (let ((current-id (var-get last-move-id)))
    (var-set last-move-id (+ current-id u1))
    (+ current-id u1)
  )
)

(define-private (increment-vaccine-id)
  (let ((current-id (var-get last-vaccine-id)))
    (var-set last-vaccine-id (+ current-id u1))
    (+ current-id u1)
  )
)

(define-private (increment-vaccination-id)
  (let ((current-id (var-get last-vaccination-id)))
    (var-set last-vaccination-id (+ current-id u1))
    (+ current-id u1)
  )
)

(define-private (increment-feeding-schedule-id)
  (let ((current-id (var-get last-feeding-schedule-id)))
    (var-set last-feeding-schedule-id (+ current-id u1))
    (+ current-id u1)
  )
)

(define-private (increment-performance-record-id)
  (let ((current-id (var-get last-performance-record-id)))
    (var-set last-performance-record-id (+ current-id u1))
    (+ current-id u1)
  )
)

;; public functions

;; Administrative functions
(define-public (authorize-herd-manager (manager principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set herd-managers manager true)
    (ok true)
  )
)

(define-public (revoke-herd-manager (manager principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-delete herd-managers manager)
    (ok true)
  )
)

(define-public (authorize-veterinarian (vet principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set authorized-veterinarians vet true)
    (ok true)
  )
)

(define-public (revoke-veterinarian (vet principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-delete authorized-veterinarians vet)
    (ok true)
  )
)

;; Herd management functions
(define-public (create-herd 
    (name (string-ascii 100))
    (description (string-ascii 300))
    (location (string-ascii 200))
    (max-capacity uint)
    (herd-type (string-ascii 50))
  )
  (let 
    (
      (herd-id (increment-herd-id))
      (current-time stacks-block-height)
    )
    (asserts! (is-herd-manager tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-string name) ERR_INVALID_INPUT)
    (asserts! (is-valid-string location) ERR_INVALID_INPUT)
    (asserts! (is-valid-string herd-type) ERR_INVALID_INPUT)
    (asserts! (> max-capacity u0) ERR_INVALID_INPUT)
    
    (map-set herd-registry herd-id {
      name: name,
      description: description,
      location: location,
      manager: tx-sender,
      created-date: current-time,
      status: "active",
      cattle-count: u0,
      max-capacity: max-capacity,
      herd-type: herd-type
    })
    
    (var-set total-herds (+ (var-get total-herds) u1))
    (ok herd-id)
  )
)

(define-public (add-cattle-to-herd (herd-id uint) (cattle-id uint) (role (string-ascii 30)) (notes (string-ascii 200)))
  (let 
    (
      (herd-data (unwrap! (map-get? herd-registry herd-id) ERR_HERD_NOT_FOUND))
      (current-time stacks-block-height)
      (move-id (increment-move-id))
    )
    (asserts! (is-herd-manager-for-herd herd-id tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? herd-members { herd-id: herd-id, cattle-id: cattle-id })) ERR_CATTLE_ALREADY_IN_HERD)
    (asserts! (< (get cattle-count herd-data) (get max-capacity herd-data)) ERR_INVALID_INPUT)
    
    (map-set herd-members { herd-id: herd-id, cattle-id: cattle-id } {
      joined-date: current-time,
      role: role,
      notes: notes
    })
    
    (map-set location-history { cattle-id: cattle-id, move-id: move-id } {
      from-herd: none,
      to-herd: herd-id,
      from-location: "",
      to-location: (get location herd-data),
      move-date: current-time,
      reason: "added to herd",
      authorized-by: tx-sender
    })
    
    (map-set herd-registry herd-id (merge herd-data { cattle-count: (+ (get cattle-count herd-data) u1) }))
    (ok move-id)
  )
)

(define-public (remove-cattle-from-herd (herd-id uint) (cattle-id uint) (reason (string-ascii 200)))
  (let 
    (
      (herd-data (unwrap! (map-get? herd-registry herd-id) ERR_HERD_NOT_FOUND))
      (member-data (unwrap! (map-get? herd-members { herd-id: herd-id, cattle-id: cattle-id }) ERR_CATTLE_NOT_IN_HERD))
      (current-time stacks-block-height)
      (move-id (increment-move-id))
    )
    (asserts! (is-herd-manager-for-herd herd-id tx-sender) ERR_NOT_AUTHORIZED)
    
    (map-delete herd-members { herd-id: herd-id, cattle-id: cattle-id })
    
    (map-set location-history { cattle-id: cattle-id, move-id: move-id } {
      from-herd: (some herd-id),
      to-herd: u0,
      from-location: (get location herd-data),
      to-location: "removed from herd",
      move-date: current-time,
      reason: reason,
      authorized-by: tx-sender
    })
    
    (map-set herd-registry herd-id (merge herd-data { cattle-count: (- (get cattle-count herd-data) u1) }))
    (ok move-id)
  )
)

(define-public (transfer-cattle-between-herds 
    (cattle-id uint)
    (from-herd-id uint)
    (to-herd-id uint)
    (reason (string-ascii 200))
  )
  (let 
    (
      (from-herd-data (unwrap! (map-get? herd-registry from-herd-id) ERR_HERD_NOT_FOUND))
      (to-herd-data (unwrap! (map-get? herd-registry to-herd-id) ERR_HERD_NOT_FOUND))
      (member-data (unwrap! (map-get? herd-members { herd-id: from-herd-id, cattle-id: cattle-id }) ERR_CATTLE_NOT_IN_HERD))
      (current-time stacks-block-height)
      (move-id (increment-move-id))
    )
    (asserts! (or (is-herd-manager-for-herd from-herd-id tx-sender) (is-herd-manager-for-herd to-herd-id tx-sender)) ERR_NOT_AUTHORIZED)
    (asserts! (< (get cattle-count to-herd-data) (get max-capacity to-herd-data)) ERR_INVALID_INPUT)
    (asserts! (is-none (map-get? herd-members { herd-id: to-herd-id, cattle-id: cattle-id })) ERR_CATTLE_ALREADY_IN_HERD)
    
    (map-delete herd-members { herd-id: from-herd-id, cattle-id: cattle-id })
    (map-set herd-members { herd-id: to-herd-id, cattle-id: cattle-id } {
      joined-date: current-time,
      role: (get role member-data),
      notes: (get notes member-data)
    })
    
    (map-set location-history { cattle-id: cattle-id, move-id: move-id } {
      from-herd: (some from-herd-id),
      to-herd: to-herd-id,
      from-location: (get location from-herd-data),
      to-location: (get location to-herd-data),
      move-date: current-time,
      reason: reason,
      authorized-by: tx-sender
    })
    
    (map-set herd-registry from-herd-id (merge from-herd-data { cattle-count: (- (get cattle-count from-herd-data) u1) }))
    (map-set herd-registry to-herd-id (merge to-herd-data { cattle-count: (+ (get cattle-count to-herd-data) u1) }))
    (ok move-id)
  )
)

;; Vaccination management
(define-public (schedule-herd-vaccination 
    (herd-id uint)
    (vaccine-name (string-ascii 100))
    (description (string-ascii 300))
    (due-date uint)
    (batch-number (string-ascii 50))
  )
  (let 
    (
      (vaccine-id (increment-vaccine-id))
      (herd-data (unwrap! (map-get? herd-registry herd-id) ERR_HERD_NOT_FOUND))
    )
    (asserts! (is-authorized-veterinarian tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-string vaccine-name) ERR_INVALID_INPUT)
    (asserts! (is-valid-string description) ERR_INVALID_INPUT)
    (asserts! (> due-date stacks-block-height) ERR_INVALID_DATE)
    
    (map-set vaccination-schedules { herd-id: herd-id, vaccine-id: vaccine-id } {
      vaccine-name: vaccine-name,
      description: description,
      due-date: due-date,
      veterinarian: tx-sender,
      batch-number: batch-number,
      administered-date: none,
      next-due-date: none,
      status: "scheduled"
    })
    
    (ok vaccine-id)
  )
)

(define-public (administer-individual-vaccination 
    (cattle-id uint)
    (vaccine-id uint)
    (herd-id uint)
    (reaction (string-ascii 200))
    (effectiveness (string-ascii 50))
  )
  (let 
    (
      (vaccination-id (increment-vaccination-id))
      (current-time stacks-block-height)
    )
    (asserts! (is-authorized-veterinarian tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-some (map-get? vaccination-schedules { herd-id: herd-id, vaccine-id: vaccine-id })) ERR_CATTLE_NOT_FOUND)
    (asserts! (is-some (map-get? herd-members { herd-id: herd-id, cattle-id: cattle-id })) ERR_CATTLE_NOT_IN_HERD)
    
    (map-set individual-vaccinations { cattle-id: cattle-id, vaccination-id: vaccination-id } {
      vaccine-id: vaccine-id,
      herd-id: herd-id,
      administered-date: current-time,
      veterinarian: tx-sender,
      reaction: reaction,
      effectiveness: effectiveness
    })
    
    (ok vaccination-id)
  )
)

;; Feeding management
(define-public (create-feeding-schedule 
    (herd-id uint)
    (feed-type (string-ascii 100))
    (quantity-per-animal uint)
    (frequency (string-ascii 50))
    (feeding-times (string-ascii 200))
    (nutrition-notes (string-ascii 300))
  )
  (let 
    (
      (schedule-id (increment-feeding-schedule-id))
      (herd-data (unwrap! (map-get? herd-registry herd-id) ERR_HERD_NOT_FOUND))
    )
    (asserts! (is-herd-manager-for-herd herd-id tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-string feed-type) ERR_INVALID_INPUT)
    (asserts! (is-valid-string frequency) ERR_INVALID_INPUT)
    (asserts! (> quantity-per-animal u0) ERR_INVALID_INPUT)
    
    (map-set feeding-schedules schedule-id {
      herd-id: herd-id,
      feed-type: feed-type,
      quantity-per-animal: quantity-per-animal,
      frequency: frequency,
      feeding-times: feeding-times,
      nutrition-notes: nutrition-notes,
      created-by: tx-sender,
      active: true
    })
    
    (ok schedule-id)
  )
)

;; Performance tracking
(define-public (record-performance 
    (cattle-id uint)
    (weight (optional uint))
    (milk-production (optional uint))
    (health-score uint)
    (breeding-condition (string-ascii 50))
    (notes (string-ascii 300))
  )
  (let 
    (
      (record-id (increment-performance-record-id))
      (current-time stacks-block-height)
    )
    (asserts! (is-herd-manager tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (and (>= health-score u1) (<= health-score u10)) ERR_INVALID_INPUT)
    (asserts! (is-valid-string breeding-condition) ERR_INVALID_INPUT)
    
    (map-set performance-tracking { cattle-id: cattle-id, record-id: record-id } {
      record-date: current-time,
      weight: weight,
      milk-production: milk-production,
      health-score: health-score,
      breeding-condition: breeding-condition,
      notes: notes,
      recorded-by: tx-sender
    })
    
    (ok record-id)
  )
)

;; Herd status management
(define-public (update-herd-status (herd-id uint) (new-status (string-ascii 20)))
  (let 
    (
      (herd-data (unwrap! (map-get? herd-registry herd-id) ERR_HERD_NOT_FOUND))
    )
    (asserts! (is-herd-manager-for-herd herd-id tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-string new-status) ERR_INVALID_INPUT)
    
    (map-set herd-registry herd-id (merge herd-data { status: new-status }))
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-herd-info (herd-id uint))
  (map-get? herd-registry herd-id)
)

(define-read-only (get-herd-member-info (herd-id uint) (cattle-id uint))
  (map-get? herd-members { herd-id: herd-id, cattle-id: cattle-id })
)

(define-read-only (get-location-history (cattle-id uint) (move-id uint))
  (map-get? location-history { cattle-id: cattle-id, move-id: move-id })
)

(define-read-only (get-vaccination-schedule (herd-id uint) (vaccine-id uint))
  (map-get? vaccination-schedules { herd-id: herd-id, vaccine-id: vaccine-id })
)

(define-read-only (get-individual-vaccination (cattle-id uint) (vaccination-id uint))
  (map-get? individual-vaccinations { cattle-id: cattle-id, vaccination-id: vaccination-id })
)

(define-read-only (get-feeding-schedule (schedule-id uint))
  (map-get? feeding-schedules schedule-id)
)

(define-read-only (get-performance-record (cattle-id uint) (record-id uint))
  (map-get? performance-tracking { cattle-id: cattle-id, record-id: record-id })
)

(define-read-only (get-total-herds)
  (var-get total-herds)
)

(define-read-only (is-herd-manager-check (manager principal))
  (is-herd-manager manager)
)

(define-read-only (is-authorized-veterinarian-check (vet principal))
  (is-authorized-veterinarian vet)
)

(define-read-only (get-last-herd-id)
  (var-get last-herd-id)
)
