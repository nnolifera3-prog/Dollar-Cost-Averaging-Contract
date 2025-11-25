(define-data-var next-schedule-id uint u0)

(define-map balances { owner: principal } { available: uint })

(define-map schedules
  { owner: principal, id: uint }
  { token: principal,
    interval: uint,
    amount: uint,
    next-execution: uint,
    active: bool })

(define-map positions
  { owner: principal, token: principal }
  { total-invested: uint,
    units-purchased: uint })

(define-constant ERR-INVALID-AMOUNT u100)
(define-constant ERR-INVALID-INTERVAL u101)
(define-constant ERR-NO-SCHEDULE u102)
(define-constant ERR-NOT-ACTIVE u103)
(define-constant ERR-NOT-OWNER u104)
(define-constant ERR-TOO-SOON u105)
(define-constant ERR-INSUFFICIENT-BALANCE u106)

(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) (err ERR-INVALID-AMOUNT))
    (let
      (
        (current (default-to { available: u0 }
                    (map-get? balances { owner: tx-sender })))
        (new-balance (+ (get available current) amount))
      )
      (map-set balances { owner: tx-sender } { available: new-balance })
    )
    (ok true)))

(define-public (create-schedule (token principal) (interval uint) (amount uint))
  (begin
    (asserts! (> amount u0) (err ERR-INVALID-AMOUNT))
    (asserts! (> interval u0) (err ERR-INVALID-INTERVAL))
    (let
      (
        (id (+ (var-get next-schedule-id) u1))
      )
      (var-set next-schedule-id id)
      (map-set schedules { owner: tx-sender, id: id }
        { token: token,
          interval: interval,
          amount: amount,
          next-execution: (+ block-height interval),
          active: true })
      (ok id))))

(define-public (cancel-schedule (id uint))
  (let
    (
      (entry (map-get? schedules { owner: tx-sender, id: id }))
    )
    (match entry
      schedule
        (begin
          (map-set schedules { owner: tx-sender, id: id }
            { token: (get token schedule),
              interval: (get interval schedule),
              amount: (get amount schedule),
              next-execution: (get next-execution schedule),
              active: false })
          (ok true))
      (err ERR-NO-SCHEDULE))))

(define-public (execute-dca (owner principal) (id uint))
  (let
    (
      (maybe-schedule (map-get? schedules { owner: owner, id: id }))
    )
    (match maybe-schedule schedule
      (begin
        (asserts! (is-eq owner (get owner { owner: owner })) (err ERR-NOT-OWNER))
        (asserts! (get active schedule) (err ERR-NOT-ACTIVE))
        (asserts! (>= block-height (get next-execution schedule)) (err ERR-TOO-SOON))
        (let
          (
            (current-balance (default-to { available: u0 }
                                (map-get? balances { owner: owner })))
          )
          (asserts! (>= (get available current-balance) (get amount schedule)) (err ERR-INSUFFICIENT-BALANCE))
          (let
            (
              (new-balance (- (get available current-balance) (get amount schedule)))
              (maybe-position (map-get? positions { owner: owner, token: (get token schedule) }))
              (position (default-to { total-invested: u0, units-purchased: u0 } maybe-position))
              (new-total-invested (+ (get total-invested position) (get amount schedule)))
              (new-units (+ (get units-purchased position) (get amount schedule)))
            )
            (map-set balances { owner: owner } { available: new-balance })
            (map-set positions { owner: owner, token: (get token schedule) }
              { total-invested: new-total-invested,
                units-purchased: new-units })
            (map-set schedules { owner: owner, id: id }
              { token: (get token schedule),
                interval: (get interval schedule),
                amount: (get amount schedule),
                next-execution: (+ (get next-execution schedule) (get interval schedule)),
                active: true })
            (ok true))))
      (err ERR-NO-SCHEDULE))))

(define-read-only (get-balance (owner principal))
  (default-to { available: u0 }
    (map-get? balances { owner: owner })))

(define-read-only (get-schedule (owner principal) (id uint))
  (map-get? schedules { owner: owner, id: id }))

(define-read-only (get-position (owner principal) (token principal))
  (map-get? positions { owner: owner, token: token }))