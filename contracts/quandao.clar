;; QuanDAO - Blockchain Quantum Research DAO (single-contract)
;; -----------------------------------------------------------------------------
;; Minimalistic DAO for shared discovery funding. No cross-contract calls, no traits.
;; Provides: membership, proposal lifecycle, voting, accounting-only treasury.
;; -----------------------------------------------------------------------------

;; -----------------------------------
;; Constants and error codes
;; -----------------------------------
(define-constant ERR-NOT-MEMBER u100)
(define-constant ERR-ALREADY-MEMBER u101)
(define-constant ERR-INSUFFICIENT-STAKE u102)
(define-constant ERR-PROPOSAL-NOT-FOUND u103)
(define-constant ERR-VOTING-CLOSED u104)
(define-constant ERR-ALREADY-VOTED u105)
(define-constant ERR-NOT-ADMIN u106)
(define-constant ERR-INVALID-STATUS u107)
(define-constant ERR-ZERO-AMOUNT u110)
(define-constant ERR-VOTING-NOT-STARTED u111)
(define-constant ERR-PARAM-OUT-OF-RANGE u112)

;; proposal status: u0=active, u1=passed, u2=failed, u3=funded
(define-constant STATUS-ACTIVE u0)
(define-constant STATUS-PASSED u1)
(define-constant STATUS-FAILED u2)
(define-constant STATUS-FUNDED u3)

;; -----------------------------------
;; Admin and governance parameters
(define-data-var admin principal tx-sender)
(define-data-var quorum uint u3)                       ;; min total votes required
(define-data-var proposal-duration uint u144)          ;; blocks voting stays open
(define-data-var min-stake-to-propose uint u0)         ;; logical amount
(define-data-var membership-fee uint u0)               ;; logical amount

;; simulated chain height for environments without block-height
(define-data-var current-height uint u0)

;; -----------------------------------
;; DAO accounting (logical)
(define-data-var total-members uint u0)
(define-data-var total-stake uint u0)
(define-data-var next-proposal-id uint u1)

;; -----------------------------------
;; Data maps
(define-map members
  { who: principal }
  { joined-at: uint, stake: uint, active: bool })

(define-map proposals
  { id: uint }
  {
    proposer: principal,
    title: (string-ascii 100),
    details: (string-ascii 220),
    requested: uint,
    yes-votes: uint,
    no-votes: uint,
    start-height: uint,
    end-height: uint,
    status: uint
  })

(define-map votes
  { id: uint, voter: principal }
  { choice: bool })

(define-map contributions
  { who: principal }
  { amount: uint })

(define-map disbursements
  { id: uint }
  { to: principal, amount: uint, at: uint })

;; -----------------------------------
;; Private helpers
(define-private (is-admin (p principal))
  (is-eq p (var-get admin)))

(define-private (require-admin)
  (if (not (is-eq tx-sender (var-get admin)))
      (err ERR-NOT-ADMIN)
      (ok true)))

(define-private (get-member (p principal))
  (map-get? members { who: p }))

(define-private (is-member (p principal))
  (match (get-member p)
    member (get active member)
    false))

(define-private (require-member)
  (if (is-member tx-sender)
      (ok true)
      (err ERR-NOT-MEMBER)))

(define-private (uint-add (a uint) (b uint)) (+ a b))
(define-private (uint-sub (a uint) (b uint)) (- a b))

(define-private (proposal-exists (pid uint))
  (is-some (map-get? proposals { id: pid })))

(define-private (get-proposal-unsafe (pid uint))
  (default-to
    { proposer: tx-sender,
      title: "",
      details: "",
      requested: u0,
      yes-votes: u0,
      no-votes: u0,
      start-height: u0,
      end-height: u0,
      status: STATUS-FAILED }
    (map-get? proposals { id: pid })))

;; -----------------------------------
;; Public admin functions
(define-public (set-quorum (q uint))
  (begin
    (try! (require-admin))
    (if (or (is-eq q u0) (> q u1000000))
        (err ERR-PARAM-OUT-OF-RANGE)
        (begin (var-set quorum q) (ok q)))))

(define-public (set-proposal-duration (d uint))
  (begin
    (try! (require-admin))
    (if (or (is-eq d u0) (> d u100000))
        (err ERR-PARAM-OUT-OF-RANGE)
        (begin (var-set proposal-duration d) (ok d)))))

(define-public (set-min-stake-to-propose (m uint))
  (begin
    (try! (require-admin))
    (var-set min-stake-to-propose m)
    (ok m)))

(define-public (set-membership-fee (m uint))
  (begin
    (try! (require-admin))
    (var-set membership-fee m)
    (ok m)))

(define-public (transfer-admin (new-admin principal))
  (begin
    (try! (require-admin))
    (var-set admin new-admin)
    (ok new-admin)))

(define-public (set-current-height (h uint))
  (begin
    (try! (require-admin))
    (var-set current-height h)
    (ok h)))

;; -----------------------------------
;; Public membership functions
(define-public (join (initial-stake uint))
  (let
    (
      (exists (is-member tx-sender))
      (fee (var-get membership-fee))
    )
    (if exists
        (err ERR-ALREADY-MEMBER)
        (if (< initial-stake fee)
            (err ERR-INSUFFICIENT-STAKE)
            (begin
              (map-set members { who: tx-sender }
                { joined-at: (var-get current-height), stake: initial-stake, active: true })
              (var-set total-members (uint-add (var-get total-members) u1))
              (var-set total-stake (uint-add (var-get total-stake) initial-stake))
              (map-set contributions { who: tx-sender } { amount: initial-stake })
              (ok true))))))

(define-public (add-stake (amount uint))
  (begin
    (try! (require-member))
    (if (is-eq amount u0)
        (err ERR-ZERO-AMOUNT)
        (let
          (
            (m (unwrap! (map-get? members { who: tx-sender }) (err ERR-NOT-MEMBER)))
            (new (uint-add (get stake m) amount))
            (prev (map-get? contributions { who: tx-sender }))
            (current (get amount (default-to { amount: u0 } prev)))
          )
          (begin
            (map-set members { who: tx-sender }
              { joined-at: (get joined-at m), stake: new, active: (get active m) })
            (var-set total-stake (uint-add (var-get total-stake) amount))
            (map-set contributions { who: tx-sender } { amount: (uint-add current amount) })
            (ok new))))))

(define-public (deactivate-member)
  (begin
    (try! (require-member))
    (let ((m (unwrap! (map-get? members { who: tx-sender }) (err ERR-NOT-MEMBER))))
      (map-set members { who: tx-sender }
        { joined-at: (get joined-at m), stake: (get stake m), active: false })
      (ok true))))

;; -----------------------------------
;; Proposals and voting
(define-public (propose (title (string-ascii 100)) (details (string-ascii 220)) (requested uint))
  (begin
    (try! (require-member))
    (let
      (
        (m (unwrap! (map-get? members { who: tx-sender }) (err ERR-NOT-MEMBER)))
        (minp (var-get min-stake-to-propose))
      )
      (if (< (get stake m) minp)
          (err ERR-INSUFFICIENT-STAKE)
          (let
            (
              (pid (var-get next-proposal-id))
              (start (var-get current-height))
              (end (uint-add (var-get current-height) (var-get proposal-duration)))
            )
            (begin
              (map-set proposals { id: pid }
                { proposer: tx-sender,
                  title: title,
                  details: details,
                  requested: requested,
                  yes-votes: u0,
                  no-votes: u0,
                  start-height: start,
                  end-height: end,
                  status: STATUS-ACTIVE })
              (var-set next-proposal-id (uint-add pid u1))
              (ok pid)))))))

(define-public (vote (id uint) (choice bool))
  (begin
    (try! (require-member))
    (if (not (proposal-exists id))
        (err ERR-PROPOSAL-NOT-FOUND)
        (let
          ((p (get-proposal-unsafe id)))
          (if (not (is-eq (get status p) STATUS-ACTIVE))
              (err ERR-VOTING-CLOSED)
              (if (< (var-get current-height) (get start-height p))
                  (err ERR-VOTING-NOT-STARTED)
                  (if (> (var-get current-height) (get end-height p))
                      (err ERR-VOTING-CLOSED)
                      (if (is-some (map-get? votes { id: id, voter: tx-sender }))
                          (err ERR-ALREADY-VOTED)
                          (let
                            (
                              (yes (get yes-votes p))
                              (no (get no-votes p))
                            )
                            (begin
                              (map-set votes { id: id, voter: tx-sender } { choice: choice })
                              (if choice
                                  (map-set proposals { id: id }
                                    { proposer: (get proposer p),
                                      title: (get title p),
                                      details: (get details p),
                                      requested: (get requested p),
                                      yes-votes: (uint-add yes u1),
                                      no-votes: no,
                                      start-height: (get start-height p),
                                      end-height: (get end-height p),
                                      status: (get status p) })
                                  (map-set proposals { id: id }
                                    { proposer: (get proposer p),
                                      title: (get title p),
                                      details: (get details p),
                                      requested: (get requested p),
                                      yes-votes: yes,
                                      no-votes: (uint-add no u1),
                                      start-height: (get start-height p),
                                      end-height: (get end-height p),
                                      status: (get status p) }))
                              (ok true)))))))))))

(define-public (finalize (id uint))
  (begin
    (if (not (proposal-exists id))
        (err ERR-PROPOSAL-NOT-FOUND)
        (let ((p (get-proposal-unsafe id)))
          (if (> (get end-height p) (var-get current-height))
              (err ERR-VOTING-CLOSED)
              (let
                (
                  (total (uint-add (get yes-votes p) (get no-votes p)))
                  (req (var-get quorum))
                  (passed (and (>= total req) (> (get yes-votes p) (get no-votes p))))
                )
                (begin
                  (map-set proposals { id: id }
                    { proposer: (get proposer p),
                      title: (get title p),
                      details: (get details p),
                      requested: (get requested p),
                      yes-votes: (get yes-votes p),
                      no-votes: (get no-votes p),
                      start-height: (get start-height p),
                      end-height: (get end-height p),
                      status: (if passed STATUS-PASSED STATUS-FAILED) })
                  (ok (if passed true false)))))))))

(define-public (mark-funded (id uint) (to principal) (amount uint))
  (begin
    (try! (require-admin))
    (if (not (proposal-exists id))
        (err ERR-PROPOSAL-NOT-FOUND)
        (let ((p (get-proposal-unsafe id)))
          (if (not (is-eq (get status p) STATUS-PASSED))
              (err ERR-INVALID-STATUS)
              (begin
                (map-set proposals { id: id }
                  { proposer: (get proposer p),
                    title: (get title p),
                    details: (get details p),
                    requested: (get requested p),
                    yes-votes: (get yes-votes p),
                    no-votes: (get no-votes p),
                    start-height: (get start-height p),
                    end-height: (get end-height p),
                    status: STATUS-FUNDED })
                (map-set disbursements { id: id } { to: to, amount: amount, at: (var-get current-height) })
                (ok true)))))))

;; -----------------------------------
;; Read-only view functions
(define-read-only (get-admin) (var-get admin))
(define-read-only (get-quorum) (var-get quorum))
(define-read-only (get-proposal-duration) (var-get proposal-duration))
(define-read-only (get-min-stake-to-propose) (var-get min-stake-to-propose))
(define-read-only (get-membership-fee) (var-get membership-fee))
(define-read-only (get-total-members) (var-get total-members))
(define-read-only (get-total-stake) (var-get total-stake))
(define-read-only (get-next-proposal-id) (var-get next-proposal-id))

(define-read-only (member-info (who principal))
  (map-get? members { who: who }))

(define-read-only (proposal-info (id uint))
  (map-get? proposals { id: id }))

(define-read-only (vote-info (id uint) (voter principal))
  (map-get? votes { id: id, voter: voter }))

(define-read-only (is-active-member (who principal))
  (let ((m (default-to { joined-at: u0, stake: u0, active: false } (map-get? members { who: who }))))
    (get active m)))

(define-read-only (proposal-status (id uint))
  (match (map-get? proposals { id: id })
    p (ok (get status p))
    (err ERR-PROPOSAL-NOT-FOUND)))

(define-read-only (proposal-tallies (id uint))
  (match (map-get? proposals { id: id })
    p (ok { yes: (get yes-votes p), no: (get no-votes p) })
    (err ERR-PROPOSAL-NOT-FOUND)))

(define-read-only (quorum-reached (id uint))
  (match (map-get? proposals { id: id })
    p (let ((total (uint-add (get yes-votes p) (get no-votes p))))
        (ok (>= total (var-get quorum))))
    (err ERR-PROPOSAL-NOT-FOUND)))

;; -----------------------------------
;; Sanity and examples
(define-read-only (version)
  "QuanDAO v1.0.0 - single-contract, no traits, no cross-calls")
