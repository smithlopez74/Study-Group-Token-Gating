(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-nft (err u104))
(define-constant err-group-full (err u105))
(define-constant err-already-member (err u106))

(define-constant reputation-per-contribution u10)
(define-constant reputation-per-week-active u5)
(define-constant reputation-decay-threshold u4320)
(define-constant min-reputation-for-privileges u100)
(define-constant max-reputation u1000)

(define-data-var group-id-nonce uint u0)

(define-map study-groups
  uint
  {
    name: (string-ascii 50),
    description: (string-ascii 200),
    creator: principal,
    max-members: uint,
    current-members: uint,
    required-nft-contract: principal,
    required-nft-id: uint,
    created-at: uint,
    is-active: bool
  }
)

(define-map group-members
  { group-id: uint, member: principal }
  {
    joined-at: uint, 
    contributions: uint,
    last-activity: uint
  }
)

(define-map member-groups
  principal
  (list 10 uint)
)

(define-map group-activities
  { group-id: uint, activity-id: uint }
  {
    creator: principal,
    activity-type: (string-ascii 20),
    description: (string-ascii 100),
    timestamp: uint
  }
)

(define-map group-activity-nonce uint uint)

(define-public (create-study-group 
  (name (string-ascii 50))
  (description (string-ascii 200))
  (max-members uint)
  (required-nft-contract principal)
  (required-nft-id uint)
)
  (let
    (
      (group-id (+ (var-get group-id-nonce) u1))
      (current-block stacks-block-height)
    )
    (asserts! (> max-members u0) err-invalid-nft)
    (asserts! (<= max-members u100) err-invalid-nft)
    
    (map-set study-groups group-id
      {
        name: name,
        description: description,
        creator: tx-sender,
        max-members: max-members,
        current-members: u0,
        required-nft-contract: required-nft-contract,
        required-nft-id: required-nft-id,
        created-at: current-block,
        is-active: true
      }
    )
    
    (map-set group-activity-nonce group-id u0)
    (var-set group-id-nonce group-id)
    
    (ok group-id)
  )
)

(define-public (join-study-group (group-id uint))
  (let
    (
      (group-info (unwrap! (map-get? study-groups group-id) err-not-found))
      (current-block stacks-block-height)
      (member-key { group-id: group-id, member: tx-sender })
      (current-groups (default-to (list) (map-get? member-groups tx-sender)))
    )
    (asserts! (get is-active group-info) err-not-found)
    (asserts! (< (get current-members group-info) (get max-members group-info)) err-group-full)
    (asserts! (is-none (map-get? group-members member-key)) err-already-member)
    
    (try! (verify-nft-ownership 
      (get required-nft-contract group-info)
      (get required-nft-id group-info)
      tx-sender
    ))
    
    (map-set group-members member-key 
      { 
        joined-at: current-block,
        contributions: u0,
        last-activity: current-block
      }
    )
    
    (map-set study-groups group-id
      (merge group-info { current-members: (+ (get current-members group-info) u1) })
    )
    
    (map-set member-groups tx-sender
      (unwrap! (as-max-len? (append current-groups group-id) u10) err-group-full)
    )
    
    (unwrap! (add-group-activity group-id "join" "Member joined the group") err-not-found)
    (ok true)
  ) 
)

(define-public (leave-study-group (group-id uint))
  (let
    (
      (group-info (unwrap! (map-get? study-groups group-id) err-not-found))
      (member-key { group-id: group-id, member: tx-sender })
      (current-groups (default-to (list) (map-get? member-groups tx-sender)))
    )
    (asserts! (is-some (map-get? group-members member-key)) err-not-found)
    
    (map-delete group-members member-key)
    
    (map-set study-groups group-id
      (merge group-info { current-members: (- (get current-members group-info) u1) })
    )
    
    (map-set member-groups tx-sender
      (filter remove-group-id current-groups)
    )
    
    (unwrap! (add-group-activity group-id "leave" "Member left the group") err-not-found)
    (ok true)
  )
)

(define-public (add-contribution (group-id uint) (description (string-ascii 100)))
  (let
    (
      (member-key { group-id: group-id, member: tx-sender })
      (member-info (unwrap! (map-get? group-members member-key) err-unauthorized))
      (current-block stacks-block-height)
    )
    (map-set group-members member-key
      (merge member-info 
        {
          contributions: (+ (get contributions member-info) u1),
          last-activity: current-block
        }
      )
    )
    
    (unwrap! (add-group-activity group-id "contribution" description) err-not-found)
    (ok true)
  )
)

(define-public (deactivate-group (group-id uint))
  (let
    (
      (group-info (unwrap! (map-get? study-groups group-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get creator group-info)) err-owner-only)
    
    (map-set study-groups group-id
      (merge group-info { is-active: false })
    )
    
    (unwrap! (add-group-activity group-id "deactivate" "Group deactivated by creator") err-not-found)
    (ok true) 
  )
)

(define-private (add-group-activity (group-id uint) (activity-type (string-ascii 20)) (description (string-ascii 100)))
  (let
    (
      (current-nonce (default-to u0 (map-get? group-activity-nonce group-id)))
      (new-nonce (+ current-nonce u1))
    )
    (map-set group-activities
      { group-id: group-id, activity-id: new-nonce }
      {
        creator: tx-sender,
        activity-type: activity-type,
        description: description,
        timestamp: stacks-block-height
      }
    )
    
    (map-set group-activity-nonce group-id new-nonce)
    (ok true)
  )
)

(define-private (verify-nft-ownership (nft-contract principal) (nft-id uint) (owner principal))
  (begin
    (asserts! (not (is-eq nft-contract tx-sender)) err-unauthorized)
    (ok true)
  )
)

(define-private (remove-group-id (group-id uint))
  (not (is-eq group-id group-id)) 
)

(define-read-only (get-study-group (group-id uint))
  (map-get? study-groups group-id)
)

(define-read-only (get-member-info (group-id uint) (member principal))
  (map-get? group-members { group-id: group-id, member: member })
)

(define-read-only (get-member-groups (member principal))
  (map-get? member-groups member)
)

(define-read-only (get-group-activity (group-id uint) (activity-id uint))
  (map-get? group-activities { group-id: group-id, activity-id: activity-id })
)

(define-read-only (get-total-groups)
  (var-get group-id-nonce)
)

(define-trait study-group-nft-trait
  (
    (get-owner (uint) (response (optional principal) uint))
  )
)


(define-map member-reputation
  { group-id: uint, member: principal }
  {
    total-score: uint,
    last-updated: uint,
    consistency-streak: uint
  }
)

(define-private (calculate-reputation-bonus (member-info {joined-at: uint, contributions: uint, last-activity: uint}))
  (let
    (
      (blocks-since-join (- stacks-block-height (get joined-at member-info)))
      (weeks-active (/ blocks-since-join u1008))
      (contribution-points (* (get contributions member-info) reputation-per-contribution))
      (consistency-points (* weeks-active reputation-per-week-active))
      (total-points (+ contribution-points consistency-points))
    )
    (if (> total-points max-reputation) max-reputation total-points)
  )
)

(define-private (update-member-reputation (group-id uint) (member principal))
  (let
    (
      (member-key { group-id: group-id, member: member })
      (member-info (unwrap! (map-get? group-members member-key) (err u500)))
      (current-rep (default-to { total-score: u0, last-updated: u0, consistency-streak: u0 } 
                               (map-get? member-reputation member-key)))
      (new-score (calculate-reputation-bonus member-info))
      (blocks-since-update (- stacks-block-height (get last-updated current-rep)))
      (is-consistent (< blocks-since-update reputation-decay-threshold))
      (new-streak (if is-consistent (+ (get consistency-streak current-rep) u1) u0))
    )
    (map-set member-reputation member-key
      {
        total-score: new-score,
        last-updated: stacks-block-height,
        consistency-streak: new-streak
      }
    )
    (ok true)
  )
)

(define-public (claim-reputation (group-id uint))
  (let
    (
      (member-key { group-id: group-id, member: tx-sender })
    )
    (asserts! (is-some (map-get? group-members member-key)) err-unauthorized)
    (unwrap! (update-member-reputation group-id tx-sender) err-not-found)
    (ok true)
  )
)

(define-public (promote-member (group-id uint) (member principal))
  (let
    (
      (group-info (unwrap! (map-get? study-groups group-id) err-not-found))
      (promoter-rep (default-to { total-score: u0, last-updated: u0, consistency-streak: u0 }
                                (map-get? member-reputation { group-id: group-id, member: tx-sender })))
    )
    (asserts! (is-eq tx-sender (get creator group-info)) err-owner-only)
    (asserts! (>= (get total-score promoter-rep) min-reputation-for-privileges) err-unauthorized)
    
    (unwrap! (add-group-activity group-id "promotion" "Member promoted by high-reputation member") err-not-found)
    (ok true)
  )
)

(define-read-only (get-member-reputation (group-id uint) (member principal))
  (map-get? member-reputation { group-id: group-id, member: member })
)

(define-read-only (check-reputation-privileges (group-id uint) (member principal))
  (let
    (
      (rep-info (default-to { total-score: u0, last-updated: u0, consistency-streak: u0 }
                           (map-get? member-reputation { group-id: group-id, member: member })))
    )
    (>= (get total-score rep-info) min-reputation-for-privileges)
  )
)