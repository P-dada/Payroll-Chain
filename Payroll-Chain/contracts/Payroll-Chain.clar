;; PayrollChain - Bitcoin-denominated Salary Conversion Service
;; Advanced payroll contract with comprehensive features

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-payment-locked (err u106))
(define-constant err-bonus-limit (err u107))
(define-constant err-invalid-period (err u108))

;; Data Variables
(define-data-var btc-to-stx-rate uint u50000)
(define-data-var emergency-pause bool false)
(define-data-var payment-period uint u144) ;; ~1 day in blocks
(define-data-var total-employees uint u0)
(define-data-var total-paid-stx uint u0)
(define-data-var contract-balance uint u0)

;; Data Maps
(define-map employees 
  principal 
  {
    btc-salary: uint,
    active: bool,
    last-payment: uint,
    department: (string-ascii 50),
    start-block: uint,
    total-earned: uint,
    payment-count: uint
  }
)

(define-map payment-history
  { employee: principal, payment-id: uint }
  {
    amount-stx: uint,
    btc-rate: uint,
    timestamp: uint,
    payment-type: (string-ascii 20)
  }
)

(define-map employee-bonuses
  principal
  {
    pending-bonus: uint,
    total-bonuses: uint
  }
)

(define-map department-budgets
  (string-ascii 50)
  {
    allocated: uint,
    spent: uint,
    employee-count: uint
  }
)

(define-map rate-history
  uint
  {
    rate: uint,
    timestamp: uint,
    changed-by: principal
  }
)

(define-map authorized-managers
  principal
  bool
)

(define-data-var next-payment-id uint u0)
(define-data-var next-rate-id uint u0)

;; Read-only functions

(define-read-only (get-employee (employee principal))
  (map-get? employees employee)
)

(define-read-only (get-employee-details (employee principal))
  (let (
    (emp-data (map-get? employees employee))
    (bonus-data (map-get? employee-bonuses employee))
  )
    (ok {
      employee-info: emp-data,
      bonus-info: bonus-data
    })
  )
)

(define-read-only (get-btc-rate)
  (ok (var-get btc-to-stx-rate))
)

(define-read-only (get-contract-stats)
  (ok {
    total-employees: (var-get total-employees),
    total-paid: (var-get total-paid-stx),
    current-rate: (var-get btc-to-stx-rate),
    paused: (var-get emergency-pause),
    payment-period: (var-get payment-period),
    contract-balance: (var-get contract-balance)
  })
)

(define-read-only (calculate-stx-salary (btc-sats uint))
  (let ((rate (var-get btc-to-stx-rate)))
    (ok (/ (* btc-sats rate) u100000000))
  )
)

(define-read-only (get-payment-record (employee principal) (payment-id uint))
  (map-get? payment-history { employee: employee, payment-id: payment-id })
)

(define-read-only (is-owner)
  (ok (is-eq tx-sender contract-owner))
)

(define-read-only (is-manager)
  (ok (or (is-eq tx-sender contract-owner) 
          (default-to false (map-get? authorized-managers tx-sender))))
)

(define-read-only (can-receive-payment (employee principal))
  (match (map-get? employees employee)
    emp-data 
      (let ((blocks-since-last (- stacks-block-height (get last-payment emp-data))))
        (ok {
          eligible: (and (get active emp-data) 
                        (>= blocks-since-last (var-get payment-period))),
          blocks-remaining: (if (>= blocks-since-last (var-get payment-period))
                              u0
                              (- (var-get payment-period) blocks-since-last))
        })
      )
    (ok { eligible: false, blocks-remaining: u0 })
  )
)

(define-read-only (get-department-info (department (string-ascii 50)))
  (map-get? department-budgets department)
)

(define-read-only (get-employee-tenure (employee principal))
  (match (map-get? employees employee)
    emp-data (ok (- stacks-block-height (get start-block emp-data)))
    err-not-found
  )
)

(define-read-only (estimate-next-payment (employee principal))
  (match (map-get? employees employee)
    emp-data
      (let (
        (btc-salary (get btc-salary emp-data))
        (bonus-data (default-to { pending-bonus: u0, total-bonuses: u0 } 
                                (map-get? employee-bonuses employee)))
        (bonus (get pending-bonus bonus-data))
        (total-btc (+ btc-salary bonus))
        (stx-amount (/ (* total-btc (var-get btc-to-stx-rate)) u100000000))
      )
        (ok {
          base-salary-stx: (/ (* btc-salary (var-get btc-to-stx-rate)) u100000000),
          bonus-stx: (/ (* bonus (var-get btc-to-stx-rate)) u100000000),
          total-stx: stx-amount,
          current-rate: (var-get btc-to-stx-rate)
        })
      )
    err-not-found
  )
)

;; Administrative functions

(define-public (add-manager (manager principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-managers manager true))
  )
)

(define-public (remove-manager (manager principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-managers manager))
  )
)

(define-public (toggle-emergency-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set emergency-pause (not (var-get emergency-pause))))
  )
)

(define-public (update-payment-period (new-period uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-period u0) err-invalid-period)
    (ok (var-set payment-period new-period))
  )
)

;; Employee management

(define-public (add-employee (employee principal) (btc-salary uint) (department (string-ascii 50)))
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (default-to false (map-get? authorized-managers tx-sender))) err-unauthorized)
    (asserts! (> btc-salary u0) err-invalid-amount)
    (asserts! (is-none (map-get? employees employee)) err-already-exists)
    
    ;; Add employee
    (map-set employees employee {
      btc-salary: btc-salary,
      active: true,
      last-payment: u0,
      department: department,
      start-block: stacks-block-height,
      total-earned: u0,
      payment-count: u0
    })
    
    ;; Initialize bonus tracking
    (map-set employee-bonuses employee {
      pending-bonus: u0,
      total-bonuses: u0
    })
    
    ;; Update department budget
    (match (map-get? department-budgets department)
      dept-data (map-set department-budgets department 
                  (merge dept-data { employee-count: (+ (get employee-count dept-data) u1) }))
      (map-set department-budgets department { allocated: u0, spent: u0, employee-count: u1 })
    )
    
    ;; Update total employees
    (var-set total-employees (+ (var-get total-employees) u1))
    
    (ok true)
  )
)

(define-public (update-employee-salary (employee principal) (new-btc-salary uint))
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (default-to false (map-get? authorized-managers tx-sender))) err-unauthorized)
    (asserts! (> new-btc-salary u0) err-invalid-amount)
    (let ((employee-data (unwrap! (map-get? employees employee) err-not-found)))
      (ok (map-set employees employee (merge employee-data { btc-salary: new-btc-salary })))
    )
  )
)

(define-public (transfer-employee (employee principal) (new-department (string-ascii 50)))
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (default-to false (map-get? authorized-managers tx-sender))) err-unauthorized)
    (let (
      (employee-data (unwrap! (map-get? employees employee) err-not-found))
      (old-dept (get department employee-data))
    )
      ;; Update old department
      (match (map-get? department-budgets old-dept)
        old-dept-data (map-set department-budgets old-dept
                        (merge old-dept-data { employee-count: (- (get employee-count old-dept-data) u1) }))
        true
      )
      
      ;; Update new department
      (match (map-get? department-budgets new-department)
        new-dept-data (map-set department-budgets new-department
                        (merge new-dept-data { employee-count: (+ (get employee-count new-dept-data) u1) }))
        (map-set department-budgets new-department { allocated: u0, spent: u0, employee-count: u1 })
      )
      
      ;; Update employee
      (ok (map-set employees employee (merge employee-data { department: new-department })))
    )
  )
)

(define-public (deactivate-employee (employee principal))
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (default-to false (map-get? authorized-managers tx-sender))) err-unauthorized)
    (let ((employee-data (unwrap! (map-get? employees employee) err-not-found)))
      (var-set total-employees (- (var-get total-employees) u1))
      (ok (map-set employees employee (merge employee-data { active: false })))
    )
  )
)

(define-public (reactivate-employee (employee principal))
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (default-to false (map-get? authorized-managers tx-sender))) err-unauthorized)
    (let ((employee-data (unwrap! (map-get? employees employee) err-not-found)))
      (var-set total-employees (+ (var-get total-employees) u1))
      (ok (map-set employees employee (merge employee-data { active: true })))
    )
  )
)

;; Bonus management

(define-public (add-bonus (employee principal) (bonus-sats uint))
  (begin
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (default-to false (map-get? authorized-managers tx-sender))) err-unauthorized)
    (asserts! (is-some (map-get? employees employee)) err-not-found)
    (asserts! (> bonus-sats u0) err-invalid-amount)
    
    (let (
      (current-bonus (default-to { pending-bonus: u0, total-bonuses: u0 } 
                                  (map-get? employee-bonuses employee)))
    )
      (ok (map-set employee-bonuses employee {
        pending-bonus: (+ (get pending-bonus current-bonus) bonus-sats),
        total-bonuses: (get total-bonuses current-bonus)
      }))
    )
  )
)

;; Rate management

(define-public (update-btc-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-rate u0) err-invalid-amount)
    
    ;; Record rate change in history
    (let ((rate-id (var-get next-rate-id)))
      (map-set rate-history rate-id {
        rate: new-rate,
        timestamp: stacks-block-height,
        changed-by: tx-sender
      })
      (var-set next-rate-id (+ rate-id u1))
    )
    
    (ok (var-set btc-to-stx-rate new-rate))
  )
)

;; Payment functions

(define-public (pay-employee (employee principal))
  (let (
    (employee-data (unwrap! (map-get? employees employee) err-not-found))
    (bonus-data (default-to { pending-bonus: u0, total-bonuses: u0 } 
                            (map-get? employee-bonuses employee)))
    (btc-salary (get btc-salary employee-data))
    (bonus-amount (get pending-bonus bonus-data))
    (total-btc (+ btc-salary bonus-amount))
    (current-rate (var-get btc-to-stx-rate))
    (stx-amount (/ (* total-btc current-rate) u100000000))
    (payment-id (var-get next-payment-id))
    (blocks-since-last (- stacks-block-height (get last-payment employee-data)))
  )
    (asserts! (not (var-get emergency-pause)) err-payment-locked)
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (default-to false (map-get? authorized-managers tx-sender))) err-unauthorized)
    (asserts! (get active employee-data) err-not-found)
    (asserts! (> stx-amount u0) err-invalid-amount)
    (asserts! (>= blocks-since-last (var-get payment-period)) err-payment-locked)
    
    ;; Transfer STX to employee
    (try! (stx-transfer? stx-amount tx-sender employee))
    
    ;; Record payment
    (map-set payment-history 
      { employee: employee, payment-id: payment-id }
      {
        amount-stx: stx-amount,
        btc-rate: current-rate,
        timestamp: stacks-block-height,
        payment-type: (if (> bonus-amount u0) "salary+bonus" "salary")
      }
    )
    
    ;; Update employee record
    (map-set employees employee (merge employee-data { 
      last-payment: stacks-block-height,
      total-earned: (+ (get total-earned employee-data) stx-amount),
      payment-count: (+ (get payment-count employee-data) u1)
    }))
    
    ;; Clear bonus and update totals
    (if (> bonus-amount u0)
      (map-set employee-bonuses employee {
        pending-bonus: u0,
        total-bonuses: (+ (get total-bonuses bonus-data) bonus-amount)
      })
      true
    )
    
    ;; Update department budget
    (match (map-get? department-budgets (get department employee-data))
      dept-data (map-set department-budgets (get department employee-data)
                  (merge dept-data { spent: (+ (get spent dept-data) stx-amount) }))
      true
    )
    
    ;; Update global stats
    (var-set total-paid-stx (+ (var-get total-paid-stx) stx-amount))
    (var-set next-payment-id (+ payment-id u1))
    
    (ok { 
      payment-id: payment-id,
      amount: stx-amount,
      base-salary: (/ (* btc-salary current-rate) u100000000),
      bonus: (/ (* bonus-amount current-rate) u100000000)
    })
  )
)

(define-public (pay-multiple-employees (employees-list (list 20 principal)))
  (begin
    (asserts! (not (var-get emergency-pause)) err-payment-locked)
    (asserts! (or (is-eq tx-sender contract-owner) 
                  (default-to false (map-get? authorized-managers tx-sender))) err-unauthorized)
    (ok (map pay-employee employees-list))
  )
)

;; Contract funding

(define-public (fund-contract (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok amount)
  )
)

(define-public (withdraw-funds (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get contract-balance)) err-insufficient-balance)
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (var-set contract-balance (- (var-get contract-balance) amount))
    (ok amount)
  )
)

;; Initialize contract
(begin
  (print "PayrollChain v2 contract deployed with advanced features")
)