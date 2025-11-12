;; PIT Inspection Coordinator - Powered Industrial Truck Safety Management
;; Document daily inspections, identify defects, remove unsafe vehicles, track repairs, and ensure OSHA compliance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-equipment-in-use (err u105))
(define-constant err-equipment-out-of-service (err u106))
(define-constant err-repair-not-complete (err u107))
(define-constant err-invalid-status (err u108))

;; Data Variables
(define-data-var equipment-counter uint u0)
(define-data-var inspection-counter uint u0)
(define-data-var defect-counter uint u0)
(define-data-var repair-order-counter uint u0)

;; Data Maps

;; Authorized Personnel
(define-map authorized-personnel
  principal
  {
    role: (string-ascii 50), ;; "operator", "inspector", "mechanic", "supervisor"
    active: bool,
    certification-expiry: uint,
    authorized-by: principal,
    authorization-date: uint
  }
)

;; Equipment Registry
(define-map equipment
  uint ;; equipment-id
  {
    equipment-number: (string-ascii 50),
    equipment-type: (string-ascii 50), ;; "forklift", "pallet-jack", "reach-truck", "order-picker"
    manufacturer: (string-ascii 100),
    model: (string-ascii 100),
    serial-number: (string-ascii 100),
    year: uint,
    capacity-lbs: uint,
    fuel-type: (string-ascii 20), ;; "electric", "propane", "diesel", "gasoline"
    status: (string-ascii 20), ;; "in-service", "out-of-service", "in-repair", "retired"
    last-inspection-date: uint,
    total-inspections: uint,
    total-defects: uint,
    registered-by: principal,
    registration-date: uint
  }
)

;; Inspection Records
(define-map inspections
  uint ;; inspection-id
  {
    equipment-id: uint,
    inspector: principal,
    inspection-date: uint,
    shift: (string-ascii 20), ;; "day", "night", "swing"
    inspection-type: (string-ascii 20), ;; "pre-shift", "post-repair", "periodic"
    result: (string-ascii 20), ;; "pass", "pass-with-minor-defects", "fail"
    
    ;; Checklist items (true = pass, false = fail)
    brakes-operational: bool,
    steering-operational: bool,
    horn-operational: bool,
    lights-operational: bool,
    hydraulics-operational: bool,
    mast-chains-good: bool,
    tires-good: bool,
    seatbelt-functional: bool,
    overhead-guard-intact: bool,
    load-backrest-intact: bool,
    
    defects-found: uint,
    notes: (string-ascii 500)
  }
)

;; Defect Records
(define-map defects
  uint ;; defect-id
  {
    inspection-id: uint,
    equipment-id: uint,
    reported-by: principal,
    report-date: uint,
    component: (string-ascii 100),
    severity: (string-ascii 20), ;; "minor", "major", "critical"
    description: (string-ascii 500),
    requires-out-of-service: bool,
    resolved: bool,
    repair-order-id: (optional uint),
    resolution-date: (optional uint),
    resolution-notes: (string-ascii 500)
  }
)

;; Repair Orders
(define-map repair-orders
  uint ;; repair-order-id
  {
    equipment-id: uint,
    defect-ids: (list 10 uint),
    created-by: principal,
    created-date: uint,
    assigned-to: (optional principal),
    priority: (string-ascii 20), ;; "low", "medium", "high", "critical"
    status: (string-ascii 20), ;; "open", "in-progress", "completed", "cancelled"
    
    repair-description: (string-ascii 500),
    parts-replaced: (string-ascii 500),
    labor-hours: uint,
    repair-cost: uint,
    
    completed-by: (optional principal),
    completion-date: (optional uint),
    post-repair-inspection-id: (optional uint),
    notes: (string-ascii 500)
  }
)

;; Return to Service Authorization
(define-map return-to-service-records
  uint ;; equipment-id
  {
    repair-order-id: uint,
    post-repair-inspection-id: uint,
    authorized-by: principal,
    authorization-date: uint,
    functional-tests-performed: (string-ascii 500),
    certification-notes: (string-ascii 500)
  }
)

;; Private Functions

(define-private (is-authorized (user principal))
  (match (map-get? authorized-personnel user)
    personnel (get active personnel)
    false
  )
)

(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (get-current-time)
  block-height
)

(define-private (has-role (user principal) (required-role (string-ascii 50)))
  (match (map-get? authorized-personnel user)
    personnel (and (get active personnel) (is-eq (get role personnel) required-role))
    false
  )
)

;; Public Functions

;; Authorization Management
(define-public (authorize-personnel 
  (user principal) 
  (role (string-ascii 50))
  (certification-expiry uint)
)
  (begin
    (asserts! (is-owner) err-owner-only)
    (ok (map-set authorized-personnel user {
      role: role,
      active: true,
      certification-expiry: certification-expiry,
      authorized-by: tx-sender,
      authorization-date: (get-current-time)
    }))
  )
)

(define-public (revoke-authorization (user principal))
  (begin
    (asserts! (is-owner) err-owner-only)
    (match (map-get? authorized-personnel user)
      personnel (ok (map-set authorized-personnel user (merge personnel { active: false })))
      err-not-found
    )
  )
)

;; Equipment Management
(define-public (register-equipment
  (equipment-number (string-ascii 50))
  (equipment-type (string-ascii 50))
  (manufacturer (string-ascii 100))
  (model (string-ascii 100))
  (serial-number (string-ascii 100))
  (year uint)
  (capacity-lbs uint)
  (fuel-type (string-ascii 20))
)
  (let
    (
      (equipment-id (+ (var-get equipment-counter) u1))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (> year u1900) err-invalid-input)
    (asserts! (> capacity-lbs u0) err-invalid-input)
    
    (map-set equipment equipment-id {
      equipment-number: equipment-number,
      equipment-type: equipment-type,
      manufacturer: manufacturer,
      model: model,
      serial-number: serial-number,
      year: year,
      capacity-lbs: capacity-lbs,
      fuel-type: fuel-type,
      status: "in-service",
      last-inspection-date: u0,
      total-inspections: u0,
      total-defects: u0,
      registered-by: tx-sender,
      registration-date: (get-current-time)
    })
    
    (var-set equipment-counter equipment-id)
    (ok equipment-id)
  )
)

;; Perform Inspection
(define-public (perform-inspection
  (equipment-id uint)
  (shift (string-ascii 20))
  (inspection-type (string-ascii 20))
  (brakes bool) (steering bool) (horn bool) (lights bool) (hydraulics bool)
  (mast-chains bool) (tires bool) (seatbelt bool) (overhead-guard bool) (load-backrest bool)
  (notes (string-ascii 500))
)
  (let
    (
      (inspection-id (+ (var-get inspection-counter) u1))
      (equip (unwrap! (map-get? equipment equipment-id) err-not-found))
      (all-pass (and brakes (and steering (and horn (and lights (and hydraulics 
                     (and mast-chains (and tires (and seatbelt (and overhead-guard load-backrest))))))))))
      (result (if all-pass "pass" "fail"))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-eq (get status equip) "in-service") err-equipment-out-of-service)
    
    ;; Record inspection
    (map-set inspections inspection-id {
      equipment-id: equipment-id,
      inspector: tx-sender,
      inspection-date: (get-current-time),
      shift: shift,
      inspection-type: inspection-type,
      result: result,
      brakes-operational: brakes,
      steering-operational: steering,
      horn-operational: horn,
      lights-operational: lights,
      hydraulics-operational: hydraulics,
      mast-chains-good: mast-chains,
      tires-good: tires,
      seatbelt-functional: seatbelt,
      overhead-guard-intact: overhead-guard,
      load-backrest-intact: load-backrest,
      defects-found: u0,
      notes: notes
    })
    
    ;; Update equipment
    (map-set equipment equipment-id (merge equip {
      last-inspection-date: (get-current-time),
      total-inspections: (+ (get total-inspections equip) u1)
    }))
    
    (var-set inspection-counter inspection-id)
    (ok inspection-id)
  )
)

;; Report Defect
(define-public (report-defect
  (inspection-id uint)
  (equipment-id uint)
  (component (string-ascii 100))
  (severity (string-ascii 20))
  (description (string-ascii 500))
  (requires-out-of-service bool)
)
  (let
    (
      (defect-id (+ (var-get defect-counter) u1))
      (equip (unwrap! (map-get? equipment equipment-id) err-not-found))
      (inspection (unwrap! (map-get? inspections inspection-id) err-not-found))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-eq (get equipment-id inspection) equipment-id) err-invalid-input)
    
    ;; Record defect
    (map-set defects defect-id {
      inspection-id: inspection-id,
      equipment-id: equipment-id,
      reported-by: tx-sender,
      report-date: (get-current-time),
      component: component,
      severity: severity,
      description: description,
      requires-out-of-service: requires-out-of-service,
      resolved: false,
      repair-order-id: none,
      resolution-date: none,
      resolution-notes: ""
    })
    
    ;; Update equipment defect count
    (map-set equipment equipment-id (merge equip {
      total-defects: (+ (get total-defects equip) u1)
    }))
    
    ;; Update inspection defect count
    (map-set inspections inspection-id (merge inspection {
      defects-found: (+ (get defects-found inspection) u1)
    }))
    
    ;; Auto remove from service if critical
    (if requires-out-of-service
      (map-set equipment equipment-id (merge equip {
        status: "out-of-service",
        total-defects: (+ (get total-defects equip) u1)
      }))
      true
    )
    
    (var-set defect-counter defect-id)
    (ok defect-id)
  )
)

;; Remove Equipment from Service
(define-public (remove-from-service (equipment-id uint) (reason (string-ascii 500)))
  (let
    (
      (equip (unwrap! (map-get? equipment equipment-id) err-not-found))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-eq (get status equip) "in-service") err-invalid-status)
    
    (ok (map-set equipment equipment-id (merge equip {
      status: "out-of-service"
    })))
  )
)

;; Create Repair Order
(define-public (create-repair-order
  (equipment-id uint)
  (defect-ids (list 10 uint))
  (priority (string-ascii 20))
  (repair-description (string-ascii 500))
  (assigned-to (optional principal))
)
  (let
    (
      (repair-order-id (+ (var-get repair-order-counter) u1))
      (equip (unwrap! (map-get? equipment equipment-id) err-not-found))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    
    (map-set repair-orders repair-order-id {
      equipment-id: equipment-id,
      defect-ids: defect-ids,
      created-by: tx-sender,
      created-date: (get-current-time),
      assigned-to: assigned-to,
      priority: priority,
      status: "open",
      repair-description: repair-description,
      parts-replaced: "",
      labor-hours: u0,
      repair-cost: u0,
      completed-by: none,
      completion-date: none,
      post-repair-inspection-id: none,
      notes: ""
    })
    
    ;; Update equipment status
    (map-set equipment equipment-id (merge equip {
      status: "in-repair"
    }))
    
    (var-set repair-order-counter repair-order-id)
    (ok repair-order-id)
  )
)

;; Complete Repair
(define-public (complete-repair
  (repair-order-id uint)
  (parts-replaced (string-ascii 500))
  (labor-hours uint)
  (repair-cost uint)
  (notes (string-ascii 500))
)
  (let
    (
      (repair-order (unwrap! (map-get? repair-orders repair-order-id) err-not-found))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (or (is-eq (get status repair-order) "open") 
                  (is-eq (get status repair-order) "in-progress")) err-invalid-status)
    
    (ok (map-set repair-orders repair-order-id (merge repair-order {
      status: "completed",
      parts-replaced: parts-replaced,
      labor-hours: labor-hours,
      repair-cost: repair-cost,
      completed-by: (some tx-sender),
      completion-date: (some (get-current-time)),
      notes: notes
    })))
  )
)

;; Authorize Return to Service
(define-public (authorize-return-to-service
  (equipment-id uint)
  (repair-order-id uint)
  (post-repair-inspection-id uint)
  (functional-tests (string-ascii 500))
  (certification-notes (string-ascii 500))
)
  (let
    (
      (equip (unwrap! (map-get? equipment equipment-id) err-not-found))
      (repair-order (unwrap! (map-get? repair-orders repair-order-id) err-not-found))
      (inspection (unwrap! (map-get? inspections post-repair-inspection-id) err-not-found))
    )
    (asserts! (is-authorized tx-sender) err-unauthorized)
    (asserts! (is-eq (get status repair-order) "completed") err-repair-not-complete)
    (asserts! (is-eq (get result inspection) "pass") err-invalid-input)
    (asserts! (is-eq (get equipment-id inspection) equipment-id) err-invalid-input)
    
    ;; Record return to service
    (map-set return-to-service-records equipment-id {
      repair-order-id: repair-order-id,
      post-repair-inspection-id: post-repair-inspection-id,
      authorized-by: tx-sender,
      authorization-date: (get-current-time),
      functional-tests-performed: functional-tests,
      certification-notes: certification-notes
    })
    
    ;; Update equipment status
    (map-set equipment equipment-id (merge equip {
      status: "in-service"
    }))
    
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-equipment (equipment-id uint))
  (map-get? equipment equipment-id)
)

(define-read-only (get-inspection (inspection-id uint))
  (map-get? inspections inspection-id)
)

(define-read-only (get-defect (defect-id uint))
  (map-get? defects defect-id)
)

(define-read-only (get-repair-order (repair-order-id uint))
  (map-get? repair-orders repair-order-id)
)

(define-read-only (get-return-to-service-record (equipment-id uint))
  (map-get? return-to-service-records equipment-id)
)

(define-read-only (get-personnel-status (user principal))
  (map-get? authorized-personnel user)
)

(define-read-only (get-equipment-count)
  (var-get equipment-counter)
)

(define-read-only (get-inspection-count)
  (var-get inspection-counter)
)

(define-read-only (get-defect-count)
  (var-get defect-counter)
)

(define-read-only (get-repair-order-count)
  (var-get repair-order-counter)
)


;; title: pit-inspection-coordinator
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

