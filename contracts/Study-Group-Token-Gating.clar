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

(define-constant milestone-basic-activity u25)
(define-constant milestone-high-engagement u75) 
(define-constant milestone-super-active u150)
(define-constant reward-basic u500000)
(define-constant reward-high u1500000)
(define-constant reward-super u3000000)
(define-constant min-members-for-rewards u3)

(define-constant err-not-mentor (err u107))
(define-constant err-already-has-mentor (err u108))
(define-constant err-cannot-mentor-self (err u109))
(define-constant err-max-mentees-reached (err u110))
(define-constant max-mentees-per-mentor u5)
(define-constant mentor-bonus-per-mentee-contribution u3)
(define-constant min-contributions-to-mentor u5)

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



(define-map group-rewards
  uint
  {
    total-earned: uint,
    last-milestone: uint,
    rewards-claimed: uint,
    milestone-achieved-at: uint
  }
)

(define-map reward-distributions
  { group-id: uint, distribution-id: uint }
  {
    total-amount: uint,
    per-member-share: uint,
    eligible-members: uint,
    distributed-at: uint
  }
)

(define-map member-reward-claims
  { group-id: uint, member: principal, distribution-id: uint }
  { amount-claimed: uint, claimed-at: uint }
)

(define-data-var reward-distribution-nonce uint u0)

(define-private (calculate-total-group-activity (group-id uint))
  (let
    (
      (group-info (unwrap! (map-get? study-groups group-id) u0))
      (activity-count (default-to u0 (map-get? group-activity-nonce group-id)))
    )
    (+ activity-count (* (get current-members group-info) u2))
  )
)

(define-private (check-milestone-eligibility (group-id uint))
  (let
    (
      (group-info (unwrap! (map-get? study-groups group-id) (err u404)))
      (total-activity (calculate-total-group-activity group-id))
      (current-rewards (default-to { total-earned: u0, last-milestone: u0, rewards-claimed: u0, milestone-achieved-at: u0 }
                                  (map-get? group-rewards group-id)))
    )
    (asserts! (>= (get current-members group-info) min-members-for-rewards) (err u400))
    (asserts! (get is-active group-info) (err u401))
    
    (if (and (>= total-activity milestone-super-active) (< (get last-milestone current-rewards) milestone-super-active))
        (ok { milestone: milestone-super-active, reward: reward-super })
        (if (and (>= total-activity milestone-high-engagement) (< (get last-milestone current-rewards) milestone-high-engagement))
            (ok { milestone: milestone-high-engagement, reward: reward-high })
            (if (and (>= total-activity milestone-basic-activity) (< (get last-milestone current-rewards) milestone-basic-activity))
                (ok { milestone: milestone-basic-activity, reward: reward-basic })
                (err u402)
            )
        )
    )
  )
)

(define-public (claim-milestone-reward (group-id uint))
  (let
    (
      (milestone-info (unwrap! (check-milestone-eligibility group-id) err-unauthorized))
      (current-rewards (default-to { total-earned: u0, last-milestone: u0, rewards-claimed: u0, milestone-achieved-at: u0 }
                                  (map-get? group-rewards group-id)))
      (reward-amount (get reward milestone-info))
    )
    (map-set group-rewards group-id
      {
        total-earned: (+ (get total-earned current-rewards) reward-amount),
        last-milestone: (get milestone milestone-info),
        rewards-claimed: (get rewards-claimed current-rewards),
        milestone-achieved-at: stacks-block-height
      }
    )
    
    (unwrap! (add-group-activity group-id "milestone" "Group achieved activity milestone and earned rewards") err-not-found)
    (ok reward-amount)
  )
)

(define-public (distribute-group-rewards (group-id uint))
  (let
    (
      (group-info (unwrap! (map-get? study-groups group-id) err-not-found))
      (reward-info (unwrap! (map-get? group-rewards group-id) err-not-found))
      (available-rewards (- (get total-earned reward-info) (get rewards-claimed reward-info)))
      (member-count (get current-members group-info))
      (distribution-id (+ (var-get reward-distribution-nonce) u1))
      (per-member-amount (/ available-rewards member-count))
    )
    (asserts! (is-eq tx-sender (get creator group-info)) err-owner-only)
    (asserts! (> available-rewards u0) err-not-found)
    (asserts! (> member-count u0) err-not-found)
    
    (map-set reward-distributions 
      { group-id: group-id, distribution-id: distribution-id }
      {
        total-amount: available-rewards,
        per-member-share: per-member-amount,
        eligible-members: member-count,
        distributed-at: stacks-block-height
      }
    )
    
    (map-set group-rewards group-id
      (merge reward-info { rewards-claimed: (get total-earned reward-info) })
    )
    
    (var-set reward-distribution-nonce distribution-id)
    (unwrap! (add-group-activity group-id "distribution" "Rewards distributed to group members") err-not-found)
    (ok distribution-id)
  )
)

(define-read-only (get-group-rewards (group-id uint))
  (map-get? group-rewards group-id)
)

(define-read-only (get-reward-distribution (group-id uint) (distribution-id uint))
  (map-get? reward-distributions { group-id: group-id, distribution-id: distribution-id })
)

(define-read-only (check-milestone-status (group-id uint))
  (let
    (
      (total-activity (calculate-total-group-activity group-id))
      (current-rewards (default-to { total-earned: u0, last-milestone: u0, rewards-claimed: u0, milestone-achieved-at: u0 }
                                  (map-get? group-rewards group-id)))
    )
    {
      current-activity: total-activity,
      next-milestone: (if (< (get last-milestone current-rewards) milestone-basic-activity)
                         milestone-basic-activity
                         (if (< (get last-milestone current-rewards) milestone-high-engagement)
                             milestone-high-engagement
                             milestone-super-active)),
      progress-percentage: (/ (* total-activity u100) milestone-super-active)
    }
  )
)


(define-map group-mentors
  { group-id: uint, mentor: principal }
  {
    total-mentees: uint,
    active-mentees: uint,
    total-mentee-contributions: uint,
    mentor-since: uint,
    bonus-reputation-earned: uint
  }
)

(define-map mentorship-relationships
  { group-id: uint, mentee: principal }
  {
    mentor: principal,
    started-at: uint,
    mentee-contributions-under-mentor: uint,
    is-active: bool
  }
)

(define-public (become-mentor (group-id uint))
  (let
    (
      (member-key { group-id: group-id, member: tx-sender })
      (member-info (unwrap! (map-get? group-members member-key) err-unauthorized))
      (mentor-key { group-id: group-id, mentor: tx-sender })
    )
    (asserts! (>= (get contributions member-info) min-contributions-to-mentor) err-unauthorized)
    (asserts! (is-none (map-get? group-mentors mentor-key)) err-already-exists)
    (map-set group-mentors mentor-key
      {
        total-mentees: u0,
        active-mentees: u0,
        total-mentee-contributions: u0,
        mentor-since: stacks-block-height,
        bonus-reputation-earned: u0
      }
    )
    (unwrap! (add-group-activity group-id "mentorship" "Member became a mentor") err-not-found)
    (ok true)
  )
)

(define-public (request-mentorship (group-id uint) (mentor principal))
  (let
    (
      (member-key { group-id: group-id, member: tx-sender })
      (mentor-key { group-id: group-id, mentor: mentor })
      (mentee-key { group-id: group-id, mentee: tx-sender })
      (mentor-info (unwrap! (map-get? group-mentors mentor-key) err-not-mentor))
    )
    (asserts! (not (is-eq tx-sender mentor)) err-cannot-mentor-self)
    (asserts! (is-some (map-get? group-members member-key)) err-unauthorized)
    (asserts! (is-none (map-get? mentorship-relationships mentee-key)) err-already-has-mentor)
    (asserts! (< (get active-mentees mentor-info) max-mentees-per-mentor) err-max-mentees-reached)
    (map-set mentorship-relationships mentee-key
      {
        mentor: mentor,
        started-at: stacks-block-height,
        mentee-contributions-under-mentor: u0,
        is-active: true
      }
    )
    (map-set group-mentors mentor-key
      (merge mentor-info 
        {
          total-mentees: (+ (get total-mentees mentor-info) u1),
          active-mentees: (+ (get active-mentees mentor-info) u1)
        }
      )
    )
    (ok true)
  )
)

(define-public (record-mentee-progress (group-id uint))
  (let
    (
      (mentee-key { group-id: group-id, mentee: tx-sender })
      (relationship (unwrap! (map-get? mentorship-relationships mentee-key) err-not-found))
      (mentor-key { group-id: group-id, mentor: (get mentor relationship) })
      (mentor-info (unwrap! (map-get? group-mentors mentor-key) err-not-mentor))
      (bonus-rep mentor-bonus-per-mentee-contribution)
    )
    (asserts! (get is-active relationship) err-unauthorized)
    (map-set mentorship-relationships mentee-key
      (merge relationship 
        { mentee-contributions-under-mentor: (+ (get mentee-contributions-under-mentor relationship) u1) }
      )
    )
    (map-set group-mentors mentor-key
      (merge mentor-info
        {
          total-mentee-contributions: (+ (get total-mentee-contributions mentor-info) u1),
          bonus-reputation-earned: (+ (get bonus-reputation-earned mentor-info) bonus-rep)
        }
      )
    )
    (ok bonus-rep)
  )
)

(define-read-only (get-mentor-info (group-id uint) (mentor principal))
  (map-get? group-mentors { group-id: group-id, mentor: mentor })
)

(define-read-only (get-mentorship-relationship (group-id uint) (mentee principal))
  (map-get? mentorship-relationships { group-id: group-id, mentee: mentee })
)

(define-read-only (is-mentor (group-id uint) (member principal))
  (is-some (map-get? group-mentors { group-id: group-id, mentor: member }))
)


(define-map group-challenges
  { group-id: uint, challenge-id: uint }
  {
    title: (string-ascii 60),
    description: (string-ascii 150),
    creator: principal,
    difficulty-multiplier: uint,
    max-completions: uint,
    current-completions: uint,
    created-at: uint,
    deadline: uint,
    is-active: bool
  }
)

(define-map challenge-completions
  { group-id: uint, challenge-id: uint, member: principal }
  {
    completed-at: uint,
    completion-rank: uint,
    bonus-points-earned: uint
  }
)

(define-map group-challenge-nonce
  uint
  uint
)

(define-constant base-challenge-points u20)
(define-constant first-place-multiplier u3)
(define-constant second-place-multiplier u2)
(define-constant err-challenge-expired (err u111))
(define-constant err-challenge-full (err u112))
(define-constant err-already-completed (err u113))

(define-public (launch-challenge 
  (group-id uint)
  (title (string-ascii 60))
  (description (string-ascii 150))
  (difficulty-multiplier uint)
  (max-completions uint)
  (blocks-until-deadline uint)
)
  (let
    (
      (group-info (unwrap! (map-get? study-groups group-id) err-not-found))
      (current-nonce (default-to u0 (map-get? group-challenge-nonce group-id)))
      (challenge-id (+ current-nonce u1))
      (deadline (+ stacks-block-height blocks-until-deadline))
    )
    (asserts! (is-eq tx-sender (get creator group-info)) err-owner-only)
    (asserts! (get is-active group-info) err-not-found)
    (asserts! (and (>= difficulty-multiplier u1) (<= difficulty-multiplier u5)) err-invalid-nft)
    (asserts! (> max-completions u0) err-invalid-nft)
    
    (map-set group-challenges { group-id: group-id, challenge-id: challenge-id }
      {
        title: title,
        description: description,
        creator: tx-sender,
        difficulty-multiplier: difficulty-multiplier,
        max-completions: max-completions,
        current-completions: u0,
        created-at: stacks-block-height,
        deadline: deadline,
        is-active: true
      }
    )
    
    (map-set group-challenge-nonce group-id challenge-id)
    (unwrap! (add-group-activity group-id "challenge" "New challenge launched") err-not-found)
    (ok challenge-id)
  )
)

(define-public (complete-challenge (group-id uint) (challenge-id uint))
  (let
    (
      (member-key { group-id: group-id, member: tx-sender })
      (challenge-key { group-id: group-id, challenge-id: challenge-id })
      (completion-key { group-id: group-id, challenge-id: challenge-id, member: tx-sender })
      (challenge-info (unwrap! (map-get? group-challenges challenge-key) err-not-found))
      (current-rank (+ (get current-completions challenge-info) u1))
      (rank-multiplier (if (is-eq current-rank u1)
                          first-place-multiplier
                          (if (is-eq current-rank u2)
                              second-place-multiplier
                              u1)))
      (bonus-points (* (* base-challenge-points (get difficulty-multiplier challenge-info)) rank-multiplier))
    )
    (asserts! (is-some (map-get? group-members member-key)) err-unauthorized)
    (asserts! (get is-active challenge-info) err-not-found)
    (asserts! (< stacks-block-height (get deadline challenge-info)) err-challenge-expired)
    (asserts! (< (get current-completions challenge-info) (get max-completions challenge-info)) err-challenge-full)
    (asserts! (is-none (map-get? challenge-completions completion-key)) err-already-completed)
    
    (map-set challenge-completions completion-key
      {
        completed-at: stacks-block-height,
        completion-rank: current-rank,
        bonus-points-earned: bonus-points
      }
    )
    
    (map-set group-challenges challenge-key
      (merge challenge-info { current-completions: current-rank })
    )
    
    (unwrap! (add-group-activity group-id "completion" "Challenge completed by member") err-not-found)
    (ok bonus-points)
  )
)

(define-read-only (get-challenge (group-id uint) (challenge-id uint))
  (map-get? group-challenges { group-id: group-id, challenge-id: challenge-id })
)

(define-read-only (get-challenge-completion (group-id uint) (challenge-id uint) (member principal))
  (map-get? challenge-completions { group-id: group-id, challenge-id: challenge-id, member: member })
)

(define-read-only (get-active-challenges-count (group-id uint))
  (default-to u0 (map-get? group-challenge-nonce group-id))
)