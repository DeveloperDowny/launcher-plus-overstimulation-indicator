"""Hardcoded inventory: activities (with HSP-based weights) and apps/websites.

Weights are 1-10: how strongly the activity overstimulates a highly sensitive
person (Aron, *The Highly Sensitive Person*: sensory intensity, emotional
processing depth, social pressure, and interruption all raise arousal).
Negative weights are calming activities: they lower the level instead of raising it.
Weight 0 is neutral: logged, but the level doesn't move.
Edit freely - this file is the single source of truth. After editing, run
`python inventory.py` to regenerate web/inventory.json for the web app.
"""

# id -> (label, weight, mode keywords)
ACTIVITIES = {
    "short_videos":   ("Rapidly scrolling short videos", 10, ["reels", "shorts", "spotlight", "scroll"]),
    "loud_video":     ("Videos with loud audio / flashing visuals / rapid cuts", 9, ["video", "watch", "loud"]),
    "games":          ("Fast-paced mobile games", 9, ["game", "play"]),
    "puzzle_game":    ("Calm puzzle game (sudoku)", 2, ["puzzle", "sudoku"]),
    "intense_convo":  ("Emotionally intense conversations", 8, ["dm", "dms", "heated", "intense"]),
    "before_sleep":   ("Phone use before sleep", 8, ["bedtime", "sleep", "night"]),
    "app_switching":  ("Switching rapidly between apps", 8, []),  # auto-detected, see launcher.py
    "checking_loop":  ("Reopening the same app repeatedly", 6, []),  # auto-detected, see app.js / launcher.py
    "doomscroll":     ("Doomscrolling", 8, ["doomscroll", "doom"]),
    "obsessive_scroll": ("Obsessive, compulsive scrolling in a browser", 12, ["obsessivescroll", "obsessive"]),  # keep the highest weight
    "news":           ("Reading news feeds", 7, ["news", "feed", "headlines"]),
    "group_chats":    ("Participating in group chats", 7, ["group", "groups"]),
    "after_busy_day": ("Phone use right after a busy day", 7, ["tired", "evening", "busyday"]),
    "notifications":  ("Checking notifications repeatedly", 6, ["notifications", "notifs", "inbox"]),
    "social_profiles": ("Browsing social media profiles", 6, ["profile", "profiles"]),
    "shopping":       ("Shopping / browsing recommendations", 6, ["shop", "shopping", "deals"]),
    "work_messages":  ("Checking messages while working/studying", 6, ["working", "work", "study", "studying"]),
    "ai_chat":        ("AI chat across unrelated topics", 5, ["ask", "ai"]),
    "long_articles":  ("Long, information-dense articles", 4, ["read", "article", "articles", "paper", "papers"]),
    "utility_task":   ("Quick utility task (payments, rides, maps)", 1, ["pay", "ride", "navigate", "map", "maps"]),
    "creative_work":  ("Focused creative or coding work", 2, ["code", "edit", "create", "record"]),
    # --- calming activities (negative weight = recovery) ---
    "breathing":      ("Guided breathing", -4, ["breathe", "breathing"]),
    "meditation":     ("Guided meditation / body scan", -4, ["meditate", "meditation", "bodyscan"]),
    "calm_music":     ("Calming instrumental music", -3, ["music", "calm", "instrumental"]),
    "nature_sounds":  ("Nature sounds", -3, ["nature", "sounds"]),
    "relaxation":     ("Guided relaxation exercise", -3, ["relax", "relaxation"]),
    "brain_dump":     ("Brain dump in a notes app", -3, ["dump", "braindump", "notes"]),
    "journaling":     ("Journaling / gratitude reflection", -3, ["journal", "journaling", "gratitude"]),
    "stretching":     ("Gentle stretching / yoga", -3, ["stretch", "stretching", "yoga"]),
    "sleep_audio":    ("Sleep story / bedtime audio", -3, ["sleepstory", "story"]),
    "calm_reading":   ("Familiar book, calming fiction or poetry", -2, ["fiction", "poetry", "novel", "calmread"]),
    # Kindle: calming in every mode except learning
    "kindle_reading": ("Reading on Kindle", -2, ["reading", "read"]),
    "kindle_bedtime": ("Reading on Kindle before bed", -3, ["bedtime", "night", "sleep"]),
    "kindle_learning": ("Learning from a book on Kindle", 4, ["learning", "study"]),
    "audiobook":      ("Familiar audiobook", -2, ["audiobook", "listen"]),
    "mood_checkin":   ("Simple mood check-in", -2, ["mood", "checkin"]),
    "nature_visuals": ("Calming nature photos / slow nature video", -2, ["photos", "scenery", "slow"]),
    "screen_timer":   ("Timer for a screen break / sitting quietly", -2, ["timer", "quiet", "sit"]),
    "trusted_msg":    ("One message to a trusted person", -2, ["trusted", "friend"]),
    "trusted_call":   ("A call with a trusted person", -2, ["call", "trustedcall"]),
    "trusted_vc":     ("A video call with a trusted person", -2, ["vc", "videocall", "trustedvc"]),
    "reading":        ("Reading a physical book", -2, ["reading", "book"]),
    "reading_bedtime": ("Reading a physical book at bedtime", -3, ["bedtime", "night"]),
    # --- neutral (weight 0: logged only, level unchanged) ---
    "going_to_sleep": ("Going to sleep", 0, ["bed", "gotosleep"]),
    "back_to_work":   ("Going back to work", 0, ["backtowork", "resume"]),
    "roulette":       ("Spin the calming-activity roulette", 0, ["spin", "roulette"]),
    "roulette_morning": ("Roulette with the morning reflections list", 0, ["morning", "reflections"]),
    "roulette_physical_care": ("Roulette with the physical care list", 0, ["physical", "care", "physicalcare"]),
    "roulette_fruit": ("Roulette with the fruit list", 0, ["fruit", "fruits"]),
    "roulette_alternatives": ("Roulette with alternatives to obsessive scrolling", 0, ["alternatives", "alt", "instead"]),
    "roulette_gentle": ("Roulette with gentle ideas for when you're worn out", 0, ["gentle", "tired", "lowkey"]),
    "roulette_dsa":   ("Roulette with the DSA problems list", 0, ["dsa", "leetcode", "problems"]),
    "clock_check":    ("Checking the clock / alarm", 0, ["clock", "alarm"]),
    "travel_log":     ("Travel log", 0, ["travel", "journey"]),
    "protein_breakfast": ("Protein breakfast", 0, ["proteinbreakfast"]),
    "protein_lunch":  ("Protein lunch", 0, ["proteinlunch"]),
    "protein_snacks": ("Protein snacks", 0, ["proteinsnacks"]),
    "protein_dinner": ("Protein dinner", 0, ["proteindinner"]),
    "pickleball":     ("Pickleball", 0, ["pickleball"]),
    "surya_namaskar": ("Surya namaskar", -3, ["suryanamaskar", "sunsalutation"]),
    "walk":           ("Walk", -2, ["walk", "walking"]),
    "playing_guitar": ("Playing guitar", -3, ["guitar", "practice"]),
    "drink_water":    ("Drink water", 0, ["water", "drink"]),
    # Quad 2 (Covey, The 7 Habits): important, not urgent. One activity per weight; each app's quad2 mode uses the tier below.
    "quad2_w0":       ("Quad 2: important, not urgent", 0, ["quad2", "q2", "quad"]),
    "quad2_w1":       ("Quad 2: important, not urgent", 1, ["quad2", "q2", "quad"]),
    "quad2_w2":       ("Quad 2: important, not urgent", 2, ["quad2", "q2", "quad"]),
    "quad2_w3":       ("Quad 2: important, not urgent", 3, ["quad2", "q2", "quad"]),
    "quad2_w4":       ("Quad 2: important, not urgent", 4, ["quad2", "q2", "quad"]),
    "quad2_w5":       ("Quad 2: important, not urgent", 5, ["quad2", "q2", "quad"]),
    "gym":            ("Gym workout", -1, ["gym", "workout"]),
    "gita_a_day":     ("Bhagwat Gita a Day", 0, ["gita", "verse"]),
    "breakfast":      ("Breakfast", 0, ["breakfast"]),
    "lunch":          ("Lunch", 0, ["lunch"]),
    "dinner":         ("Dinner", 0, ["dinner"]),
    "habits_mental":  ("7 Habits: mental", 0, ["mental"]),
    "weekly_planning": ("Weekly Compass: planning the week", 0, ["planning", "weekly"]),
}

# when a launch or "feel" pushes the level into the frayed band, this list is
# copied to the clipboard and the roulette site is opened
ROULETTE_URL = "https://roulette-s-v1.el.r.appspot.com/"
ROULETTE_CLIPBOARD = """Visualize your comfort place for 1 min, 1
Count breaths 1 set, 1
Count breaths 2 set, 1
One headspace session, 1
One headspace podcast, 1
One headspace sleep sound, 1
Reading any book 3 pages, 1
Reading book 10 pages, 1
Reading boom 10 minutes, 1
Gently bring attention to current task, 1"""

# the first launch of each day copies this list (instead of the calming one) and opens the roulette;
# copied verbatim, so the "$" stand-ins and repeated lines are as supplied
ROULETTE_MORNING_CLIPBOARD = """As humans$ it's natural to experience challenging emotions. We can ignore them$ resist them$ or use them to better understand the mind., 1
The more we can notice when the mind wants to be somewhere else more 'me-time' we discover in our life., 2
By observing our resistance to challenging emotions we both suffering and prevent the emotion from escalating, 1
Emotions come and go$ but there's something deeper. If we listen$ we sense of inner peace and calm., 1
It is in letting go of expectation$ allowing the mind to be free$ that we discover a sense of ease., 1
There is nothing that is stable$ and there is nothing that can be defined. That's freedom., 1
By chasing a time in the past that felt good$ we miss out on the present moment and deny ourselves the chance to feel better in the future., 1
By being clear about what meditation is not$ we create the space for what it is., 1
When we live with awareness: everything looks sharper$ sounds clearer$ feels richer$ smells stronger and tastes better., 1
We assume it's the world around us that causes that feeling of busyness$ but often$ it's the movement of our mind., 1
It's not our external environment that dictates our happiness$ but instead$ our relationship to that environment., 1
As long as we are attached to the idea of this and that$ we will always be limited in our experience of life, 1
In meditation$ we might give memories more weight. But letting go doesn't mean we lose them. We just find peace., 1
So much of confusion arises from choice. When we simplify life and reduce these options we experience more clarity., 1
Only in realizing the simple truth of our shared human condition can we discover inner and outer peace., 1
Love for others and love for one's self are the same. We often lean toward one over the other but meditation shows us there's room for both., 1
Finding the time to look after the mind is incredibly serious$ yet ultimately it's about taking ourselves a little less seriously., 1
So long as we are talking$ there is no room to listen. So long as the mind is busy$ there is no room for quiet., 1
When we train the mind$ we're learning to listen$ not just to our thoughts and feelings$ but also to those around us., 1
If we know how to listen to our intuition$ and if we learn to trust that feeling$ then we know which way to go., 1
When we push hard for an answer$ we mostly remain confused. In letting go we create the space for what's needed., 1
Happiness and contentment are different. It's hard to feel happy when we're sad. Contentment lets us live peacefully no matter what., 1
Contentment is not found in the the realization that contentment is pursuit of external wishes$ but in right here and always has been., 1
To live wisely is to keep death by our side$ appreciating each precious moment and finding peace with the impermanent nature of life., 1
We meditate to remind ourselves that$ like the blue sky$ our enlightened nature is always with us. Even when it's obscured by clouds., 1
Meditation helps us feel accepted and heard. We don't have to solve anything. We just need to listen with kindness., 1
So long as we want a troubling emotion to leave us$ we give it renewed attention and energy to stay., 1
Just because our eyes are open$ does not mean we are awake. Just because our eyes are closed$ does not mean we are asleep., 1
Although the attitude of meditation is effortless$ the commitment to sit each day requires an undeniable effort$ however gentle., 1
Everything we do$ say$ and think$ impacts our world. Our potential is for change., 1
What we do in life isn't so important. It's the way we choose to live and the way we connect with those around us that matters most., 1
Striving to be liked by each and every person is ultimately fruitless. ease with yourself., 1
It's not enough to only be calm when we meditate. The real journey is bringing that calm into every other area of life., 1
When we meditate$ we practice approaching the mind with curiosity and kindness. This is a good way to approach the rest of the day too., 1
No amount of meditation will help prevent harm if we are living in a destructive environment., 1
We are not listening to the mind to find a solution$ but rather for it to be heard and understood., 1
The essence of meditation is to notice things as they are$ not how we want them to be., 1
In meditation we must let go of everything$ even those experiences we deem to be special. Putting them down$ we continue on our way., 1"""

# the first launch of the day, and the roulette "morning" mode, copy the morning list, wait this long, then open the site
ROULETTE_DELAY_S = 1.0
ROULETTE_PHYSICAL_CARE = """Hair care and scalp health, 1
Hair growth and hair loss prevention, 1
Premature greying prevention and management, 1
Dandruff prevention and treatment, 1
Scalp hygiene and exfoliation, 1
Hair washing frequency and shampoo selection, 1
Hair conditioning and moisturising, 1
Hair oiling and its benefits, 1
Facial skin care and cleansing, 1
Skin moisturising and hydration, 1
Sunscreen and UV protection, 1
Skin exfoliation and dead skin removal, 1
Acne prevention and treatment, 1
Blackheads and whiteheads management, 1
Dark circles and under-eye care, 1
Puffiness and eye bags management, 1
Skin pigmentation and uneven skin tone, 1
Skin ageing and wrinkle prevention, 1
Skin elasticity and collagen health, 1
Lip care and lip hydration, 1
Neck care and pigmentation, 1
Elbow and knee skin care, 1
Underarm hygiene and pigmentation, 1
Back acne prevention and treatment, 1
Body odour prevention and management, 1
Body moisturising and hydration, 1
Hand care and skin protection, 1
Nail care and nail hygiene, 1
Cuticle care, 1
Foot hygiene and daily foot care, 1
Foot moisturising and cracked heel prevention, 1
Toenail care and fungal infection prevention, 1
Foot odour prevention, 1
Callus and corn management, 1
Footwear selection and foot support, 1
Eye health and vision preservation, 1
Eye strain and digital eye fatigue prevention, 1
Screen time and eye protection, 1
Eye lubrication and dry eye prevention, 1
Eye hygiene and eyelid care, 1
Regular eye examinations, 1
Hearing health and noise protection, 1
Ear hygiene and earwax management, 1
Ear infection prevention, 1
Nose hygiene and nasal health, 1
Sinus health and congestion management, 1
Oral hygiene and brushing techniques, 1
Flossing and interdental cleaning, 1
Tongue cleaning and oral hygiene, 1
Gum health and gingivitis prevention, 1
Cavity prevention and dental health, 1
Tooth sensitivity management, 1
Teeth whitening and stain prevention, 1
Bad breath prevention, 1
Dental checkups and professional cleaning, 1
Wisdom teeth and dental alignment, 1
Jaw health and TMJ care, 1
Neck mobility and flexibility, 1
Neck posture and forward head posture correction, 1
Shoulder mobility and stability, 1
Shoulder pain prevention, 1
Upper back health and mobility, 1
Lower back health and mobility, 1
Spinal alignment and posture, 1
Spinal flexibility and mobility, 1
Core strength and stability, 1
Hip mobility and flexibility, 1
Hip strength and joint health, 1
Knee health and injury prevention, 1
Ankle mobility and stability, 1
Wrist mobility and flexibility, 1
Elbow joint health, 1
Joint mobility and flexibility, 1
Joint pain prevention and management, 1
Bone density and bone health, 1
Osteoporosis prevention, 1
Muscle strength and maintenance, 1
Muscle recovery and soreness management, 1
Muscle flexibility and stretching, 1
Tendon and ligament health, 1
Posture during sitting and working, 1
Ergonomics and workstation setup, 1
Walking posture and gait health, 1
Foot arch health and flat feet management, 1
Balance and coordination, 1
Injury prevention and physical conditioning, 1
Heart health and cardiovascular fitness, 1
Blood pressure monitoring and management, 1
Cholesterol management, 1
Blood circulation and vascular health, 1
Blood sugar regulation and metabolic health, 1
Diabetes prevention and screening, 1
Lung health and breathing capacity, 1
Breathing techniques and respiratory health, 1
Liver health and liver function, 1
Kidney health and kidney function, 1
Bladder health and urinary hygiene, 1
Gut health and digestive wellness, 1
Stomach health and gastric wellness, 1
Acid reflux and heartburn management, 1
Bloating and gas management, 1
Constipation prevention and bowel health, 1
Diarrhoea prevention and digestive health, 1
Gut microbiome and beneficial bacteria, 1
Dietary fibre and digestive health, 1
Hydration and daily water intake, 1
Nutritional balance and healthy eating, 1
Protein intake and muscle maintenance, 1
Micronutrients and vitamin requirements, 1
Iron levels and anaemia prevention, 1
Vitamin D and calcium management, 1
Vitamin B12 and neurological health, 1
Magnesium and electrolyte balance, 1
Omega-3 intake and essential fatty acids, 1
Food allergies and food intolerances, 1
Food safety and food hygiene, 1
Eating habits and mindful eating, 1
Healthy body weight management, 1
Metabolic rate and metabolic health, 1
Thyroid health and hormonal regulation, 1
Pancreatic health and insulin function, 1
Immune system health and immunity, 1
Lymphatic system and lymph circulation, 1
Spleen health and immune function, 1
Gut parasite prevention and intestinal health, 1
Sleep quality and sleep hygiene, 1
Sleep posture and sleeping ergonomics, 1
Pillow and mattress selection, 1
Circadian rhythm and sleep regulation, 1
Daily energy levels and fatigue management, 1
Stress management and its physical effects, 1
Nervous system health, 1
Brain health and cognitive function, 1
Memory and concentration maintenance, 1
Headache and migraine prevention, 1
Migraine triggers and management, 1
Dizziness and balance health, 1
Mental fatigue and physical recovery, 1
Hormonal health and endocrine function, 1
Adrenal gland health and stress response, 1
Reproductive health and fertility awareness, 1
Testicular health and self-examination, 1
Prostate health and preventive screening, 1
Penile hygiene and genital skin care, 1
Sexual health and sexual hygiene, 1
Sexual function and erectile health, 1
Hernia awareness and prevention, 1
Pelvic floor strength and mobility, 1
Perineal hygiene and care, 1
Body hygiene and daily bathing practices, 1
Personal hygiene and intimate-area care, 1
Sweating and temperature regulation, 1
Clothing hygiene and fabric selection, 1
Laundry hygiene and skin protection, 1
Sun exposure and vitamin D balance, 1
Heat exposure and heat exhaustion prevention, 1
Cold exposure and temperature management, 1
Insect bite and mosquito bite prevention, 1
Wound cleaning and basic first aid, 1
Scar prevention and wound healing, 1
Burn prevention and burn care, 1
Fungal infection prevention, 1
Bacterial infection prevention, 1
Viral infection prevention, 1
Skin infection recognition and management, 1
Allergy prevention and management, 1
Regular full-body health checkups, 1
Blood tests and preventive health screening, 1
Cancer awareness and age-appropriate screening, 1
Vaccination and immunisation schedule, 1
Dental preventive checkups, 1
Vision and hearing screening, 1
Body measurements and health tracking, 1
Resting heart rate and cardiovascular tracking, 1
Fitness assessment and physical performance, 1
Daily movement and sedentary lifestyle prevention, 1
Walking and daily step goals, 1
Strength training and resistance exercise, 1
Cardiovascular exercise and endurance, 1
Mobility routines and daily stretching, 1
Breathing and relaxation routines, 1
Recovery days and physical rest, 1"""
# roulette modes that copy a list, wait, then open the site: activity -> the list it copies
ROULETTE_FRUITS = """Guava$ https://blinkit.com/dc/vegetables-fruits/fresh-fruits/, 1
Pomegranate$ https://blinkit.com/prn/pomegranate/prid/317559, 1
Papaya$ https://blinkit.com/prn/fresh-papaya-600-g/prid/323617, 1
Banana$ https://blinkit.com/cn/vegetables-fruits/fruits/cid/1487/1503, 1
Orange$ https://blinkit.com/dc/vegetables-fruits/fresh-fruits/, 1
Kiwi$ https://blinkit.com/dc/vegetables-fruits/fresh-fruits/, 1
Apple$ https://blinkit.com/dc/vegetables-fruits/fresh-fruits/, 1
Sweet Lime (Mosambi)$ https://blinkit.com/cn/fresh-fruits/cid/14/1503, 1
Grapes$ https://blinkit.com/dc/vegetables-fruits/fresh-fruits/, 1
Avocado$ https://blinkit.com/dc/vegetables-fruits/fresh-fruits/, 1"""
ROULETTE_ALTERNATIVES = """Do 20 push-ups$ squats$ or burpees to burn off nervous energy., 1
Take a cold shower or splash ice water on your face to reset your nervous system., 1
Practice box breathing (inhale 4 seconds$ hold 4$ exhale 4$ hold 4)., 1
Go for a brisk walk outside without your phone., 1
Do progressive muscle relaxation from your toes to your forehead., 1
Practice "urge surfing" by observing the craving for 10–15 minutes without acting on it., 1
Do a 5-minute unfiltered brain dump on paper to release anxious thoughts., 1
Use the HALT check-in to see if you are Hungry$ Angry$ Lonely$ or Tired., 1
Ground yourself with the 5-4-3-2-1 sensory technique., 1
Listen to a short guided meditation to sit with uncomfortable feelings., 1
Play a fast-paced video game or puzzle that requires active focus., 1
Cook or bake something from scratch using your hands., 1
Put on headphones and listen to high-energy music or a gripping podcast., 1
Practice a hands-on skill like sketching$ juggling$ origami$ or playing an instrument., 1
Tackle a quick 10-minute chore like cleaning your desk or washing dishes., 1
Call or send a voice note to a friend., 1
Move to a public or shared space like a living room$ library$ or café., 1
Spend time petting or walking an animal., 1
Read a chapter of fiction or an engaging biography., 1
Message a friend to plan a hangout or weekend activity., 1"""
# for when you're exhausted after overstimulation but still want something interesting: low screen and low stimulation,
# built from what the launches show (Keep, YouTube Music, Kindle, 7 Habits, Surya namaskar, Headspace, Gita, walks, guitar)
ROULETTE_GENTLE = """Pick up the guitar and learn one new chord or strum a song you already know, 2
Open Google Keep and write one idea for your solopreneur venture with no research and no tabs, 2
Read 10 pages of fiction on Kindle in your calm reading mode, 2
Do 3 slow rounds of Surya namaskar and count your breaths, 2
Put on an instrumental album on YouTube Music and follow just one instrument, 2
Read one Gita verse and write in Keep what it means for you today, 1
Brain dump on paper for 5 minutes and circle the one thing that matters most, 1
Plan tomorrow's top 3 important-not-urgent tasks on paper, 1
Take a 10 minute walk without your phone and name 5 sounds you hear, 1
Make a cup of tea and drink it by the window with no screen, 1
Slice a plate of fruit and eat it slowly noticing the taste, 1
Drink a glass of water and roll your neck and shoulders for 2 minutes, 1
Draw a quick sketch of something in the room for 10 minutes, 1
Sketch a mind map of one skill you want to build this month, 1
Write down 3 good things from today in Keep, 1
Do a paper puzzle like a crossword or sudoku for 10 minutes, 1
Pick one item from the physical care list and read up on just that, 1
Tidy one small spot like your desk or a shelf for 5 minutes, 1
Send one thoughtful message to a trusted person saying what you appreciate in them, 1
Lie down and listen to a Headspace sleepcast or a wind down session, 1
Look out of the window or step outside for 5 minutes and watch the sky, 1
Replay an old favourite song and write what it reminds you of, 1"""
# tester07's DSA sheet (the roulette's own format: "$" stands for a comma)
ROULETTE_DSA = """Set Matrix Zeros - https://leetcode.com/problems/set-matrix-zeroes/, 1
Pascal's Triangle - https://leetcode.com/problems/pascals-triangle/, 1
Next Permutation - https://leetcode.com/problems/next-permutation/, 1
Kadane's Algorithm - https://leetcode.com/problems/maximum-subarray/, 1
Sort an array of 0's$ 1's and 2's - https://leetcode.com/problems/sort-colors/, 1
Stock Buy and Sell - https://leetcode.com/problems/best-time-to-buy-and-sell-stock/, 1
Rotate Matrix - https://leetcode.com/problems/rotate-image/, 1
Merge Overlapping Subintervals - https://leetcode.com/problems/merge-intervals/, 1
Merge two sorted arrays without extra space - https://leetcode.com/problems/merge-sorted-array/, 1
Find the duplicate in an array of N+1 integers - https://leetcode.com/problems/find-the-duplicate-number/, 1
Repeat and Missing Number - https://www.interviewbit.com/problems/repeat-and-missing-number-array/, 1
Inversion of Array (Pre-req: Merge Sort) - https://www.codingninjas.com/codestudio/problems/count-inversions_615, 1
Search in a 2 D matrix - https://leetcode.com/problems/search-a-2d-matrix/, 1
Pow(x$ n) - https://leetcode.com/problems/powx-n/, 1
Majority Element (>n/2 times) - https://leetcode.com/problems/majority-element/, 1
Majority Element (n/3 times) - https://leetcode.com/problems/majority-element-ii/, 1
Grid Unique Paths - https://leetcode.com/problems/unique-paths/, 1
Reverse Pairs (Leetcode) - https://leetcode.com/problems/reverse-pairs/, 1
2Sum Problem - https://leetcode.com/problems/two-sum/, 1
4-Sum Problem - https://leetcode.com/problems/4sum/, 1
Longest Consecutive Sequence - https://leetcode.com/problems/longest-consecutive-sequence/, 1
Largest Subarray with K sum - https://practice.geeksforgeeks.org/problems/largest-subarray-with-0-sum/1, 1
Count number of subarrays with given xor K - https://www.interviewbit.com/problems/subarray-with-given-xor/, 1
Longest Substring without repeat - https://leetcode.com/problems/longest-substring-without-repeating-characters/, 1
Reverse a LinkedList - https://leetcode.com/problems/reverse-linked-list/, 1
Find the middle of LinkedList - https://leetcode.com/problems/middle-of-the-linked-list/, 1
Merge two sorted Linked List (use method used in mergeSort) - https://leetcode.com/problems/merge-two-sorted-lists/, 1
Remove N-th node from back of LinkedList - https://leetcode.com/problems/remove-nth-node-from-end-of-list/, 1
Add two numbers as LinkedList - https://leetcode.com/problems/add-two-numbers/, 1
Delete a given Node when a node is given.(0(1) solution) - https://leetcode.com/problems/delete-node-in-a-linked-list/, 1
Find intersection point of Y LinkedList - https://leetcode.com/problems/intersection-of-two-linked-lists/, 1
Detect a cycle in Linked List - https://leetcode.com/problems/linked-list-cycle/, 1
Reverse a LinkedList in groups of size k. - https://leetcode.com/problems/reverse-nodes-in-k-group/, 1
Check if a LinkedList is palindrome or not. - https://leetcode.com/problems/palindrome-linked-list/, 1
Find the starting point of the Loop of LinkedList - https://leetcode.com/problems/linked-list-cycle-ii/, 1
Flattening of a LinkedList - https://practice.geeksforgeeks.org/problems/flattening-a-linked-list/1, 1
Rotate a LinkedList - https://leetcode.com/problems/rotate-list/description/, 1
Clone a Linked List with random and next pointer - https://leetcode.com/problems/copy-list-with-random-pointer/, 1
3 sum - https://leetcode.com/problems/3sum/, 1
Trapping Rainwater - https://leetcode.com/problems/trapping-rain-water/, 1
Remove Duplicate from Sorted array - https://leetcode.com/problems/remove-duplicates-from-sorted-array/, 1
Max consecutive ones - https://leetcode.com/problems/max-consecutive-ones/, 1
N meetings in one room - https://practice.geeksforgeeks.org/problems/n-meetings-in-one-room-1587115620/1, 1
Minimum number of platforms required for a railway - https://practice.geeksforgeeks.org/problems/minimum-platforms-1587115620/1#, 1
Job sequencing Problem - https://practice.geeksforgeeks.org/problems/job-sequencing-problem-1587115620/1#, 1
Fractional Knapsack Problem - https://practice.geeksforgeeks.org/problems/fractional-knapsack-1587115620/1, 1
Greedy algorithm to find minimum number of coins - https://www.geeksforgeeks.org/find-minimum-number-of-coins-that-make-a-change/, 1
Activity Selection (it is the same as N meeting in one room) - https://practice.geeksforgeeks.org/problems/n-meetings-in-one-room-1587115620/1, 1
Subset Sums - https://practice.geeksforgeeks.org/problems/subset-sums2234/1, 1
Subset-II - https://leetcode.com/problems/subsets-ii/, 1
Combination sum-1 - https://leetcode.com/problems/combination-sum/, 1
Combination sum-2 - https://leetcode.com/problems/combination-sum-ii/, 1
Palindrome Partitioning - https://leetcode.com/problems/palindrome-partitioning/, 1
K-th permutation Sequence - https://leetcode.com/problems/permutation-sequence/, 1
Print all permutations of a string/array - https://leetcode.com/problems/permutations/, 1
N queens Problem - https://leetcode.com/problems/n-queens/, 1
Sudoko Solver - https://leetcode.com/problems/sudoku-solver/, 1
M Coloring Problem - https://practice.geeksforgeeks.org/problems/m-coloring-problem-1587115620/1#, 1
Rat in a Maze - https://practice.geeksforgeeks.org/problems/rat-in-a-maze-problem/1, 1
Word Break (print all ways) - https://bit.ly/3FxgW92, 1
The N-th root of an integer - https://bit.ly/3rj7Ib1, 1
Matrix Median - https://www.codingninjas.com/codestudio/problems/median-of-a-row-wise-sorted-matrix_1115473?utm_source=striver&utm_medium=website&utm_campaign=a_zcoursetuf, 1
Find the element that appears once in a sorted array$ and the rest element appears twice (Binary search) - https://leetcode.com/problems/single-element-in-a-sorted-array/, 1
Search element in a sorted and rotated array/ find pivot where it is rotated - https://leetcode.com/problems/search-in-rotated-sorted-array/, 1
Median of 2 sorted arrays - https://leetcode.com/problems/median-of-two-sorted-arrays/, 1
K-th element of two sorted arrays - https://practice.geeksforgeeks.org/problems/k-th-element-of-two-sorted-array1317/1, 1
Allocate Minimum Number of Pages - https://www.interviewbit.com/problems/allocate-books/, 1
Aggressive Cows - https://www.spoj.com/problems/AGGRCOW/, 1
Max heap$ Min Heap Implementation (Only for interviews) - https://www.codingninjas.com/codestudio/problems/min-heap_4691801?topList=striver-sde-sheet-problems&utm_source=striver&utm_medium=website, 1
Kth Largest Element - https://leetcode.com/problems/kth-largest-element-in-an-array/, 1
Maximum Sum Combination - https://www.interviewbit.com/problems/maximum-sum-combinations/, 1
Find Median from Data Stream - https://leetcode.com/problems/find-median-from-data-stream/, 1
Merge K sorted arrays - https://www.codingninjas.com/codestudio/problems/merge-k-sorted-arrays_975379, 1
K most frequent elements - https://leetcode.com/problems/top-k-frequent-elements/, 1
Implement Stack using Arrays - https://www.codingninjas.com/studio/problems/stack-implementation-using-array_3210209?utm_source=striver&utm_medium=website&utm_campaign=a_zcoursetuf, 1
Implement Queue using Arrays - https://www.codingninjas.com/codestudio/problems/implement-queue-using-arrays_8390825?utm_source=striver&utm_medium=website&utm_campaign=a_zcoursetuf, 1
Implement Stack using Queue (using single queue) - https://leetcode.com/problems/implement-stack-using-queues/, 1
Implement Queue using Stack (0(1) amortized method) - https://leetcode.com/problems/implement-queue-using-stacks/, 1
Check for balanced parentheses - https://leetcode.com/problems/valid-parentheses/, 1
Next Greater Element - https://leetcode.com/problems/next-greater-element-i/, 1
Sort a Stack - https://bit.ly/3nptF7k, 1
Next Smaller Element - https://www.interviewbit.com/problems/nearest-smaller-element/, 1
LRU cache (IMPORTANT) - https://leetcode.com/problems/lru-cache/, 1
LFU cache - https://leetcode.com/problems/lfu-cache/, 1
Largest rectangle in a histogram - https://leetcode.com/problems/largest-rectangle-in-histogram/, 1
Sliding Window maximum - https://leetcode.com/problems/sliding-window-maximum/, 1
Implement Min Stack - https://leetcode.com/problems/min-stack/, 1
Rotten Orange (Using BFS) - https://leetcode.com/problems/rotting-oranges/, 1
Stock span problem - https://leetcode.com/problems/online-stock-span/, 1
Find the maximum of minimums of every window size - https://bit.ly/3zUYLZz, 1
The Celebrity Problem - https://leetcode.com/accounts/login/?next=/problems/find-the-celebrity/, 1
Reverse Words in a String - https://leetcode.com/problems/reverse-words-in-a-string/, 1
Longest Palindrome in a string - https://leetcode.com/problems/longest-palindromic-substring/, 1
Roman Number to Integer and vice versa - https://leetcode.com/problems/roman-to-integer/, 1
Implement ATOI/STRSTR - https://leetcode.com/problems/string-to-integer-atoi/, 1
Longest Common Prefix - https://leetcode.com/problems/longest-common-prefix/, 1
Rabin Karp - https://leetcode.com/problems/repeated-string-match/discuss/416144/Rabin-Karp-algorithm-C%2B%2B-implementation, 1
Z-Function - https://leetcode.com/problems/implement-strstr/, 1
KMP algo / LPS(pi) array - https://leetcode.com/problems/implement-strstr/, 1
Minimum characters needed to be inserted in the beginning to make it palindromic - https://www.interviewbit.com/problems/minimum-characters-required-to-make-a-string-palindromic/, 1
Check for Anagrams - https://leetcode.com/problems/valid-anagram/, 1
Count and say - https://leetcode.com/problems/count-and-say/, 1
Compare version numbers - https://leetcode.com/problems/compare-version-numbers/, 1
Inorder Traversal - https://leetcode.com/problems/binary-tree-inorder-traversal/, 1
Preorder Traversal - https://leetcode.com/problems/binary-tree-preorder-traversal/, 1
Postorder Traversal - https://leetcode.com/problems/binary-tree-postorder-traversal/, 1
Morris Inorder Traversal - https://leetcode.com/problems/binary-tree-inorder-traversal/, 1
Morris Preorder Traversal - https://www.codingninjas.com/codestudio/problems/preorder-traversal_3838888?topList=striver-sde-sheet-problems&utm_source=striver&utm_medium=website, 1
LeftView Of Binary Tree - https://practice.geeksforgeeks.org/problems/left-view-of-binary-tree/1, 1
Bottom View of Binary Tree - https://practice.geeksforgeeks.org/problems/bottom-view-of-binary-tree/1, 1
Top View of Binary Tree - https://practice.geeksforgeeks.org/problems/top-view-of-binary-tree/1, 1
Preorder inorder postorder in a single traversal - https://bit.ly/3rlXpTX, 1
Vertical order traversal - https://leetcode.com/problems/vertical-order-traversal-of-a-binary-tree/, 1
Root to Node Path in Binary Tree - https://www.codingninjas.com/studio/problems/all-root-to-leaf-paths-in-binary-tree._983599?utm_source=striver&utm_medium=website&utm_campaign=a_zcoursetuf, 1
Max width of a Binary Tree - https://leetcode.com/problems/maximum-width-of-binary-tree/, 1
Level order Traversal / Level order traversal in spiral form - https://leetcode.com/problems/binary-tree-level-order-traversal/, 1
Height of a Binary Tree - https://leetcode.com/problems/maximum-depth-of-binary-tree/, 1
Diameter of Binary Tree - https://leetcode.com/problems/diameter-of-binary-tree/, 1
Check if the Binary tree is height-balanced or not - https://leetcode.com/problems/balanced-binary-tree/, 1
LCA in Binary Tree - https://leetcode.com/problems/lowest-common-ancestor-of-a-binary-tree/, 1
Check if two trees are identical or not - https://leetcode.com/problems/same-tree/, 1
Zig Zag Traversal of Binary Tree - https://leetcode.com/problems/binary-tree-zigzag-level-order-traversal/, 1
Boundary Traversal of Binary Tree - https://leetcode.com/problems/boundary-of-binary-tree/, 1
Maximum path sum - https://leetcode.com/problems/binary-tree-maximum-path-sum/, 1
Construct Binary Tree from inorder and preorder - https://leetcode.com/problems/construct-binary-tree-from-preorder-and-inorder-traversal/, 1
Construct Binary Tree from Inorder and Postorder - https://leetcode.com/problems/construct-binary-tree-from-inorder-and-postorder-traversal/, 1
Symmetric Binary Tree - https://leetcode.com/problems/symmetric-tree/, 1
Flatten Binary Tree to LinkedList - https://leetcode.com/problems/flatten-binary-tree-to-linked-list/, 1
Check if Binary Tree is the mirror of itself or not - https://practice.geeksforgeeks.org/problems/mirror-tree/1, 1
Check for Children Sum Property - https://www.codingninjas.com/studio/problems/children-sum-property_8357239?utm_source=striver&utm_medium=website&utm_campaign=a_zcoursetuf, 1
Populate Next Right pointers of Tree - https://leetcode.com/problems/populating-next-right-pointers-in-each-node/, 1
Search given Key in BST - https://leetcode.com/problems/search-in-a-binary-search-tree/, 1
Construct BST from given keys - https://leetcode.com/problems/convert-sorted-array-to-binary-search-tree/, 1
Construct a BST from a preorder traversal - https://leetcode.com/problems/construct-binary-search-tree-from-preorder-traversal/, 1
Check is a BT is BST or not - https://leetcode.com/problems/validate-binary-search-tree/, 1
Find LCA of two nodes in BST - https://leetcode.com/problems/lowest-common-ancestor-of-a-binary-search-tree/, 1
Find the inorder predecessor/successor of a given Key in BST. - https://practice.geeksforgeeks.org/problems/predecessor-and-successor/1, 1
Floor in a BST - https://www.codingninjas.com/codestudio/problems/floor-from-bst_920457?source=youtube&campaign=Striver_Tree_Videos&utm_source=youtube&utm_medium=affiliate&utm_campaign=Striver_Tree_Videos, 1
Ceil in a BST - https://www.codingninjas.com/codestudio/problems/ceil-from-bst_920464?source=youtube&campaign=Striver_Tree_Videos&utm_source=youtube&utm_medium=affiliate&utm_campaign=Striver_Tree_Videos, 1
Find K-th smallest element in BST - https://leetcode.com/problems/kth-smallest-element-in-a-bst/, 1
Find K-th largest element in BST - https://practice.geeksforgeeks.org/problems/kth-largest-element-in-bst/1, 1
Find a pair with a given sum in BST - https://leetcode.com/problems/two-sum-iv-input-is-a-bst/, 1
BST iterator - https://leetcode.com/problems/binary-search-tree-iterator/, 1
Size of the largest BST in a Binary Tree - https://leetcode.com/problems/maximum-sum-bst-in-binary-tree/, 1
Serialize and deserialize Binary Tree - https://leetcode.com/problems/serialize-and-deserialize-binary-tree/, 1
Binary Tree to Double Linked List - https://leetcode.com/problems/flatten-binary-tree-to-linked-list/, 1
Find median in a stream of running integers. - https://leetcode.com/problems/find-median-from-data-stream/, 1
K-th largest element in a stream. - https://leetcode.com/problems/kth-largest-element-in-a-stream/, 1
Distinct numbers in Window. - https://www.interviewbit.com/problems/distinct-numbers-in-window/, 1
K-th largest element in an unsorted array. - https://leetcode.com/problems/kth-largest-element-in-an-array/, 1
Flood-fill Algorithm - https://leetcode.com/problems/flood-fill/, 1
Clone a graph (Not that easy as it looks) - https://leetcode.com/problems/clone-graph/, 1
DFS - https://practice.geeksforgeeks.org/problems/depth-first-traversal-for-a-graph/1, 1
BFS - https://practice.geeksforgeeks.org/problems/bfs-traversal-of-graph/1, 1
Detect A cycle in Undirected Graph using BFS - https://leetcode.com/problems/course-schedule/, 1
Detect A cycle in Undirected Graph using DFS - https://leetcode.com/problems/course-schedule/, 1
Detect A cycle in a Directed Graph using DFS - https://leetcode.com/problems/course-schedule/, 1
Detect A cycle in a Directed Graph using BFS - https://leetcode.com/problems/course-schedule/, 1
Topological Sort BFS - https://practice.geeksforgeeks.org/problems/topological-sort/1, 1
Topological Sort DFS - https://practice.geeksforgeeks.org/problems/topological-sort/1, 1
Number of islands(Do in Grid and Graph Both) - https://leetcode.com/problems/number-of-islands/, 1
Bipartite Check using BFS - https://leetcode.com/problems/is-graph-bipartite/, 1
Bipartite Check using DFS - https://leetcode.com/problems/is-graph-bipartite/, 1
Strongly Connected Component(using KosaRaju's algo) - https://leetcode.com/problems/maximum-number-of-non-overlapping-substrings/discuss/766485/kosaraju-algorithm-on, 1
Dijkstra's Algorithm - https://practice.geeksforgeeks.org/problems/implementing-dijkstra-set-1-adjacency-matrix/1, 1
Bellman-Ford Algo - https://practice.geeksforgeeks.org/problems/distance-from-the-source-bellman-ford-algorithm/0/?fbclid=IwAR2_lL0T84DnciLyzMTQuVTMBOi82nTWNLuXjUgahnrtBgkphKiYk6xcyJU, 1
Floyd Warshall Algorithm - https://practice.geeksforgeeks.org/problems/implementing-floyd-warshall2042/1, 1
MST using Prim's Algo - https://practice.geeksforgeeks.org/problems/minimum-spanning-tree/1, 1
MST using Kruskal's Algo - https://practice.geeksforgeeks.org/problems/minimum-spanning-tree/1, 1
Max Product Subarray - https://leetcode.com/problems/maximum-product-subarray/, 1
Longest Increasing Subsequence - https://leetcode.com/problems/longest-increasing-subsequence/, 1
Longest Common Subsequence - https://leetcode.com/problems/longest-common-subsequence/, 1
0-1 Knapsack - https://bit.ly/3FvHbMO, 1
Edit Distance - https://leetcode.com/problems/edit-distance/, 1
Maximum sum increasing subsequence - https://practice.geeksforgeeks.org/problems/maximum-sum-increasing-subsequence4749/1, 1
Matrix Chain Multiplication - https://practice.geeksforgeeks.org/problems/matrix-chain-multiplication0303/1, 1
Minimum sum path in the matrix$ (count paths and similar type do$ also backtrack to find the Minimum path) - https://leetcode.com/problems/minimum-path-sum/, 1
Coin change - https://leetcode.com/problems/coin-change/, 1
Subset Sum - https://leetcode.com/problems/partition-equal-subset-sum/, 1
Rod Cutting - https://leetcode.com/problems/minimum-cost-to-cut-a-stick/, 1
Egg Dropping - https://practice.geeksforgeeks.org/problems/egg-dropping-puzzle-1587115620/1, 1
Word Break - https://leetcode.com/problems/word-break/, 1
Palindrome Partitioning (MCM Variation) - https://practice.geeksforgeeks.org/problems/palindromic-patitioning4845/1, 1
Maximum profit in Job scheduling - https://practice.geeksforgeeks.org/problems/job-sequencing-problem-1587115620/1, 1
Implement Trie (Prefix Tree) - https://leetcode.com/problems/implement-trie-prefix-tree/, 1
Implement Trie - 2 (Prefix Tree) - https://bit.ly/3qwT4OL, 1
Longest String with All Prefixes - https://bit.ly/3n3kedU, 1
Number of Distinct Substrings in a String - https://bit.ly/3ocRQW0, 1
Power Set (this is very important) - https://practice.geeksforgeeks.org/problems/power-set4302/1#, 1
Maximum XOR of two numbers in an array - https://leetcode.com/problems/maximum-xor-of-two-numbers-in-an-array/, 1
Maximum XOR With an Element From Array - https://leetcode.com/problems/maximum-xor-with-an-element-from-array/, 1"""
ROULETTE_COPY_LISTS = {"roulette_morning": ROULETTE_MORNING_CLIPBOARD, "roulette_physical_care": ROULETTE_PHYSICAL_CARE,
                       "roulette_fruit": ROULETTE_FRUITS, "roulette_alternatives": ROULETTE_ALTERNATIVES,
                       "roulette_gentle": ROULETTE_GENTLE, "roulette_dsa": ROULETTE_DSA}

# launching one of these (keyed by app, or by activity) shows a reminder card with one-tap next steps: optionally open a
# companion app, then the roulette with its list. A phone browser allows one new tab per tap, so each step is its own tap.
LAUNCH_EXTRAS = {
    "railone": {"opens": "swiggy", "roulette": "roulette_fruit", "rouletteLabel": "Fruit roulette (copies the list)",
                "nudge": "Travelling by train? Order fruits for the journey."},
    "obsessive_scroll": {"roulette": "roulette_alternatives", "rouletteLabel": "Open roulette: other things to do (copies the list)",
                         "nudge": "Obsessive scrolling? Try something else instead.", "covers": "doomscroll_roulette"},
}
# the same card on every doomscroll and reels/shorts option (all the infinite-scroll apps and the browsers); "covers": this card
# already offers a roulette, so the doomscroll-streak roulette nudge isn't stacked on top of it
for _act, _nudge in (("doomscroll", "Doomscrolling? Try something else instead."), ("short_videos", "Reels and shorts? Try something else instead.")):
    LAUNCH_EXTRAS[_act] = dict(LAUNCH_EXTRAS["obsessive_scroll"], nudge=_nudge)

ROULETTE_COPY_ACTIVITIES = list(ROULETTE_COPY_LISTS)

# apps whose launches count as quad 2 time by default, without tapping the quad2 mode ("*" = every mode), and keep their
# calming weights: Headspace and the reading apps. Kindle's learning mode is not in the list (it is its own thing).
QUAD2_DEFAULT = {"headspace": "*", "reading": "*", "libby": "*", "readera": "*", "google play books": "*", "poetry foundation": "*",
                 "audible": "*", "storytel": "*", "kindle": ["kindle_reading", "kindle_bedtime", "calm_reading"]}

# streaming (OTT) apps: when the real length of a session is unknown, assume this long instead of the default 20 min
OTT_APPS = ["netflix", "prime video", "hotstar", "sonyliv", "zee5", "mx player", "disney+", "apple tv", "hbo max", "hulu", "crunchyroll"]
OTT_DEFAULT_SESSION_MIN = 45
# office work: "Back to work" is a long stretch, so a session whose end was never seen counts 45 min, not 20
WORK_DEFAULT_SESSION_MIN = 45

# activities that get a bigger late-night multiplier than the default (launcher.py LATE_NIGHT_MULT)
NIGHT_MULT = {"doomscroll": 2.0}

# launching these this many times back to back (no other launch or break in between)
# triggers the same roulette nudge as hitting the frayed band
DOOMSCROLL_ACTIVITIES = ["short_videos", "social_profiles", "news", "doomscroll", "obsessive_scroll"]
DOOMSCROLL_STREAK = 3

# the person the messenger launches write to, as an international number without "+" (country code first)
MESSAGE_PHONE = "911234569899"
MESSAGE_TEXT = "Hi"

# app key -> (aliases typed by user, url, default activity, [activities it supports])
APPS = {
    "instagram": (["instagram", "insta", "ig"], "https://www.instagram.com/", "social_profiles",
                  ["short_videos", "social_profiles", "notifications", "intense_convo", "loud_video", "after_busy_day", "before_sleep", "app_switching"]),
    "youtube": (["youtube", "yt"], "https://www.youtube.com/", "loud_video",
                ["short_videos", "loud_video", "after_busy_day", "before_sleep", "app_switching",
                 "nature_sounds", "nature_visuals", "relaxation", "stretching", "meditation", "calm_music"]),
    "tiktok": (["tiktok"], "https://www.tiktok.com/", "short_videos", ["short_videos", "loud_video"]),
    "snapchat": (["snapchat", "snap"], "https://www.snapchat.com/spotlight", "short_videos", ["short_videos"]),
    "whatsapp": (["whatsapp", "wa"], f"https://wa.me/{MESSAGE_PHONE}?text={MESSAGE_TEXT}", "group_chats",
                 ["group_chats", "intense_convo", "notifications", "work_messages", "before_sleep", "app_switching", "trusted_msg", "trusted_call", "trusted_vc"]),
    "gmail": (["gmail", "email", "mail"], "mailto:contact@welabs.com", "notifications", ["notifications", "work_messages"]),
    "slack": (["slack"], "https://app.slack.com/", "work_messages", ["notifications", "group_chats", "work_messages"]),
    "teams": (["microsoft teams", "teams", "ms teams"], "https://teams.microsoft.com/", "work_messages",
              ["notifications", "group_chats", "work_messages"]),
    "telegram": (["telegram"], f"https://t.me/+{MESSAGE_PHONE}", "group_chats", ["group_chats", "intense_convo"]),
    "discord": (["discord"], "https://discord.com/app", "group_chats", ["group_chats", "work_messages"]),
    "messenger": (["messenger"], "https://www.messenger.com/", "intense_convo", ["intense_convo"]),
    "imessage": (["imessage"], f"sms:+{MESSAGE_PHONE}?&body={MESSAGE_TEXT}", "intense_convo", ["intense_convo"]),
    "chrome": (["chrome"], "https://www.google.com/", "app_switching", ["app_switching", "doomscroll", "obsessive_scroll"]),
    "brave": (["brave"], "https://play.google.com/store/apps/details?id=com.brave.browser&pcampaignid=web_share", "app_switching", ["app_switching", "doomscroll", "obsessive_scroll"]),
    "duckduckgo": (["duck duck go", "duckduckgo", "ddg"], "https://duckduckgo.com/", "app_switching", ["app_switching", "doomscroll", "obsessive_scroll"]),
    "reddit": (["reddit"], "https://www.reddit.com/", "news", ["news", "after_busy_day", "before_sleep", "app_switching"]),
    "x": (["x", "twitter"], "https://x.com/", "news", ["news", "social_profiles", "after_busy_day"]),
    "linkedin": (["linkedin"], "https://www.linkedin.com/", "social_profiles", ["social_profiles"]),
    "facebook": (["facebook", "fb"], "https://www.facebook.com/", "social_profiles", ["social_profiles"]),
    "google news": (["google news"], "https://news.google.com/", "news", ["news"]),
    "inshorts": (["inshorts"], "https://inshorts.com/", "news", ["news"]),
    "ndtv": (["ndtv"], "https://www.ndtv.com/", "news", ["news"]),
    "bbc news": (["bbc news", "bbc"], "https://www.bbc.com/news", "news", ["news"]),
    "netflix": (["netflix"], "https://www.netflix.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    # --- OTT / streaming (same profile as netflix) ---
    "prime video": (["amazon prime video", "prime video", "amazon prime", "prime"], "https://www.primevideo.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "hotstar": (["jiohotstar", "disney+ hotstar", "disney hotstar", "hotstar", "jiocinema"], "https://www.hotstar.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "sonyliv": (["sonyliv", "sony liv"], "https://www.sonyliv.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "zee5": (["zee5"], "https://www.zee5.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "mx player": (["mx player", "mxplayer"], "https://www.mxplayer.in/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "disney+": (["disney plus", "disney+", "disney"], "https://www.disneyplus.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "apple tv": (["apple tv+", "apple tv", "appletv"], "https://tv.apple.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "hbo max": (["hbo max", "hbo"], "https://www.max.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "hulu": (["hulu"], "https://www.hulu.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "crunchyroll": (["crunchyroll"], "https://www.crunchyroll.com/", "loud_video", ["loud_video", "after_busy_day", "before_sleep"]),
    "bgmi": (["bgmi"], "https://www.battlegroundsmobileindia.com/", "games", ["games"]),
    "cod mobile": (["call of duty mobile", "call of duty", "cod mobile", "cod"], "https://www.callofduty.com/mobile", "games", ["games"]),
    "free fire": (["free fire", "freefire"], "https://ff.garena.com/", "games", ["games"]),
    "clash royale": (["clash royale"], "https://clashroyale.com/", "games", ["games"]),
    "chatgpt": (["chatgpt", "gpt"], "https://chatgpt.com/", "ai_chat", ["ai_chat"]),
    "claude": (["claude"], "https://claude.ai/", "ai_chat", ["ai_chat"]),
    "gemini": (["gemini"], "https://gemini.google.com/", "ai_chat", ["ai_chat"]),
    "perplexity": (["perplexity"], "https://www.perplexity.ai/", "ai_chat", ["ai_chat"]),
    "github": (["github"], "https://github.com/", "creative_work", ["creative_work"]),
    "copilot": (["github copilot", "copilot"], "https://github.com/copilot", "ai_chat", ["ai_chat"]),
    "medium": (["medium"], "https://medium.com/", "long_articles", ["long_articles"]),
    "substack": (["substack"], "https://substack.com/", "long_articles", ["long_articles"]),
    "wikipedia": (["wikipedia", "wiki"], "https://www.wikipedia.org/", "long_articles", ["long_articles"]),
    "scholar": (["google scholar", "scholar"], "https://scholar.google.com/", "long_articles", ["long_articles"]),
    "kindle": (["kindle"], "https://play.google.com/store/apps/details?id=com.amazon.kindle", "kindle_reading", ["kindle_reading", "kindle_bedtime", "kindle_learning", "calm_reading"]),
    "amazon": (["amazon"], "https://www.amazon.in/", "shopping", ["shopping"]),
    "flipkart": (["flipkart"], "https://www.flipkart.com/", "shopping", ["shopping"]),
    "myntra": (["myntra"], "https://www.myntra.com/", "shopping", ["shopping"]),
    "ajio": (["ajio"], "https://www.ajio.com/", "shopping", ["shopping"]),
    "blinkit": (["blinkit"], "https://blinkit.com/", "shopping", ["shopping"]),
    "swiggy": (["swiggy"], "https://www.swiggy.com/", "shopping", ["shopping"]),
    "zomato": (["zomato"], "https://www.zomato.com/", "shopping", ["shopping"]),
    "pinterest": (["pinterest"], "https://www.pinterest.com/", "shopping", ["shopping"]),
    # --- calming apps / sites ---
    "spotify": (["spotify"], "https://open.spotify.com/", "calm_music", ["calm_music", "nature_sounds", "audiobook", "sleep_audio"]),
    "youtube music": (["youtube music", "ytmusic"], "https://music.youtube.com/", "calm_music", ["calm_music", "nature_sounds"]),
    "apple music": (["apple music"], "https://music.apple.com/", "calm_music", ["calm_music"]),
    "calm": (["calm app", "calm.com"], "https://www.calm.com/", "relaxation", ["relaxation", "breathing", "meditation", "nature_sounds", "sleep_audio"]),
    "headspace": (["headspace"], "https://hdsp.co/share/6af29ea1c1e253e8f497aee9", "meditation", ["meditation", "breathing", "relaxation", "sleep_audio"]),
    "medito": (["medito"], "https://meditofoundation.org/", "meditation", ["meditation", "breathing"]),
    "insight timer": (["insight timer", "insighttimer"], "https://insighttimer.com/", "meditation", ["meditation", "relaxation"]),
    "mynoise": (["mynoise"], "https://mynoise.net/", "nature_sounds", ["nature_sounds"]),
    "breathwrk": (["breathwrk"], "https://breathwrk.com/", "breathing", ["breathing"]),
    "ucla mindful": (["ucla mindful", "ucla"], "https://www.uclahealth.org/programs/marc/free-guided-meditations", "meditation", ["meditation"]),
    "libby": (["libby"], "https://libbyapp.com/", "calm_reading", ["calm_reading", "audiobook"]),
    "google play books": (["google play books", "play books"], "https://play.google.com/store/books", "calm_reading", ["calm_reading", "audiobook"]),
    "poetry foundation": (["poetry foundation", "poetry"], "https://www.poetryfoundation.org/", "calm_reading", ["calm_reading"]),
    "audible": (["audible"], "https://www.audible.in/", "audiobook", ["audiobook", "sleep_audio"]),
    "storytel": (["storytel"], "https://www.storytel.com/", "audiobook", ["audiobook"]),
    "google keep": (["google keep", "keep"], "https://keep.google.com/", "brain_dump", ["brain_dump", "journaling"]),
    "simplenote": (["simplenote"], "https://app.simplenote.com/", "brain_dump", ["brain_dump", "journaling"]),
    "notion": (["notion"], "https://www.notion.so/", "brain_dump", ["brain_dump", "journaling"]),
    "day one": (["day one", "dayone"], "https://dayoneapp.com/", "journaling", ["journaling"]),
    "daylio": (["daylio"], "https://daylio.net/", "mood_checkin", ["mood_checkin"]),
    "bearable": (["bearable"], "https://bearable.app/", "mood_checkin", ["mood_checkin"]),
    "how we feel": (["how we feel", "howwefeel"], "https://howwefeel.org/", "mood_checkin", ["mood_checkin"]),
    "unsplash": (["unsplash"], "https://unsplash.com/s/photos/nature", "nature_visuals", ["nature_visuals"]),
    "google photos": (["google photos"], "https://photos.google.com/", "nature_visuals", ["nature_visuals"]),
    "bbc earth": (["bbc earth"], "https://www.bbcearth.com/", "nature_visuals", ["nature_visuals"]),
    "alltrails": (["alltrails"], "https://www.alltrails.com/", "nature_visuals", ["nature_visuals"]),
    "down dog": (["down dog", "downdog"], "https://www.downdogapp.com/", "stretching", ["stretching"]),
    "yoga with adriene": (["yoga with adriene", "adriene"], "https://yogawithadriene.com/", "stretching", ["stretching"]),
    "timer": (["timer", "google timer"], "https://www.google.com/search?q=timer", "screen_timer", ["screen_timer"]),
    "forest": (["forest"], "https://www.forestapp.cc/", "screen_timer", ["screen_timer"]),
    "signal": (["signal"], f"https://signal.me/#p/+{MESSAGE_PHONE}", "trusted_msg", ["trusted_msg"]),
    "reading": (["reading", "physical book", "book"], "", "reading", ["reading", "reading_bedtime"]),
    "readera": (["readera", "read era"], "https://play.google.com/store/apps/details?id=org.readera", "calm_reading", ["calm_reading"]),
    "play store": (["google play store", "play store", "playstore"], "https://play.google.com/store/apps", "shopping", ["shopping"]),
    "app store": (["apple app store", "app store", "appstore"], "https://apps.apple.com/", "shopping", ["shopping"]),
    "sudoku": (["sudoku"], "https://play.google.com/store/apps/details?id=com.cronoprice.sudoku", "puzzle_game", ["puzzle_game"]),
    "vscode": (["vscode", "vs code", "visual studio code", "code"], "https://vscode.dev/", "creative_work", ["creative_work"]),
    "vercel": (["vercel"], "https://vercel.com/", "creative_work", ["creative_work"]),
    "davinci resolve": (["davinci resolve", "davinci", "resolve"], "https://www.blackmagicdesign.com/products/davinciresolve", "creative_work", ["creative_work"]),
    "cal ai": (["cal ai", "calai", "calorie tracker"], "https://www.calai.app/", "utility_task", ["utility_task"]),
    "zepp": (["zepp", "amazfit"], "https://www.zepp.com/", "utility_task", ["utility_task"]),
    # --- phone built-ins (dummy: a web page can't open native apps, so these only log) ---
    "phone": (["phone", "dialer", "call"], "", "utility_task", ["utility_task"]),
    "contacts": (["contacts"], "", "utility_task", ["utility_task"]),
    "messages": (["messages", "sms", "text"], "", "utility_task", ["utility_task"]),
    "clock": (["clock", "alarm", "stopwatch"], "", "clock_check", ["clock_check"]),
    "camera": (["camera"], "", "utility_task", ["utility_task"]),
    "video recording": (["video recording", "record video", "recording"], "", "creative_work", ["creative_work"]),
    "calculator": (["calculator", "calc"], "", "utility_task", ["utility_task"]),
    "calendar": (["calendar"], "", "utility_task", ["utility_task"]),
    "weather": (["weather"], "", "utility_task", ["utility_task"]),
    "files": (["files", "file manager"], "", "utility_task", ["utility_task"]),
    "settings": (["settings"], "", "utility_task", ["utility_task"]),
    # --- meals and movement (dummy: log only) ---
    "protein breakfast": (["protein breakfast", "protien breakfast"], "", "protein_breakfast", ["protein_breakfast"]),
    "protein lunch": (["protein lunch", "protien lunch"], "", "protein_lunch", ["protein_lunch"]),
    "protein snacks": (["protein snacks", "protein snack", "protien snacks", "protien snack"], "", "protein_snacks", ["protein_snacks"]),
    "protein dinner": (["protein dinner", "protien dinner"], "", "protein_dinner", ["protein_dinner"]),
    "surya namaskar": (["surya namaskar", "suryanamaskar", "sun salutation"], "", "surya_namaskar", ["surya_namaskar"]),
    "pickleball": (["pickleball"], "", "pickleball", ["pickleball"]),
    "gym": (["gym", "workout"], "", "gym", ["gym"]),
    "walk": (["walk", "walking"], "", "walk", ["walk"]),
    "guitar": (["playing guitar", "play guitar", "guitar"], "", "playing_guitar", ["playing_guitar"]),
    "drink water": (["drink water", "drank water", "water"], "", "drink_water", ["drink_water"]),
    # RailOne has no web app; this is the Play Store search for it (no verified direct store link)
    "railone": (["railone", "rail one", "indian railways"], "https://play.google.com/store/search?q=railone&c=apps", "utility_task", ["utility_task"]),
    "m-indicator": (["m-indicator", "mindicator", "m indicator", "m-indicator mumbai local"], "https://play.google.com/store/apps/details?id=com.mobond.mindicator", "utility_task", ["utility_task"]),
    "travel log": (["travel log", "travel", "commute", "journey"], "", "travel_log", ["travel_log"]),
    "gpay": (["google pay", "gpay"], "https://pay.google.com/", "utility_task", ["utility_task"]),
    "phonepe": (["phonepe"], "https://www.phonepe.com/", "utility_task", ["utility_task"]),
    "paytm": (["paytm"], "https://paytm.com/", "utility_task", ["utility_task"]),
    "rapido": (["rapido"], "https://play.google.com/store/apps/details?id=com.rapido.passenger", "utility_task", ["utility_task"]),
    "google maps": (["google maps", "maps"], "https://www.google.com/maps", "utility_task", ["utility_task"]),
    "roulette": (["roulette"], ROULETTE_URL, "roulette", ["roulette", "roulette_morning", "roulette_physical_care", "roulette_fruit", "roulette_alternatives", "roulette_gentle", "roulette_dsa"]),
    # --- dummy launches (no url: nothing opens, the event is just logged) ---
    "sleep": (["going to sleep", "go to sleep", "sleep", "bed"], "", "going_to_sleep", ["going_to_sleep"]),
    "back to work": (["going back to work", "back to work", "work"], "", "back_to_work", ["back_to_work"]),
    "gita a day": (["bhagwat gita a day", "bhagavad gita a day", "bhagwat gita", "bhagavad gita", "gita a day", "gita"], "https://play.google.com/store/apps/details?id=com.iskcon.shlokaplay", "gita_a_day", ["gita_a_day"]),
    "breakfast": (["breakfast"], "", "breakfast", ["breakfast"]),
    "lunch": (["lunch"], "", "lunch", ["lunch"]),
    "dinner": (["dinner"], "", "dinner", ["dinner"]),
    "7-habits": (["7-habits", "7 habits", "seven habits"], "https://mental-roulette.vercel.app/", "habits_mental", ["habits_mental"]),
    "weekly compass": (["weekly compass", "compass"], "https://weekly-compass-7-habits.vercel.app/compass", "weekly_planning", ["weekly_planning"]),
}

# --- doomscroll mode on the infinite-scroll apps, same as in the browsers: the shared "doomscroll" activity (weight 8,
# 2x late-night boost, counts toward the three-in-a-row roulette nudge). Shopping catalogues are left out.
DOOMSCROLL_APPS = ["instagram", "tiktok", "snapchat", "youtube", "facebook", "x", "reddit", "linkedin", "pinterest",
                   "google news", "inshorts", "telegram"]
for _app in DOOMSCROLL_APPS:
    _al, _url, _default, _sup = APPS[_app]
    if "doomscroll" not in _sup:
        APPS[_app] = (_al, _url, _default, _sup + ["doomscroll"])

# --- quad 2 mode for every app ----------------------------------------------------------------------------------
# Quad 2 = important but not urgent (planning, learning, health, relationships, reflection). Used deliberately and with
# focus it is never calming, and each app still carries the stimulation of its medium, so the weight is the app's
# overstimulation potential even when used with intent:
#   0 offline or log-only, audio, meditation: no screen pull       3 feeds, chats and catalogues that invite a detour
#   1 quiet tools, notes, books, utilities                         4 news feeds and loud audio-visual media (streaming)
#   2 AI chat, mail, long reading, search                          5 fast feeds, short video and fast games
# "sleep" is skipped: it is rest, and waking up already records it.
QUAD2_WEIGHTS = {
    0: ["calm", "headspace", "medito", "insight timer", "mynoise", "breathwrk", "ucla mindful", "spotify", "youtube music",
        "apple music", "timer", "forest", "clock", "protein breakfast", "protein lunch", "protein snacks", "protein dinner",
        "breakfast", "lunch", "dinner", "pickleball", "gym", "walk", "surya namaskar", "guitar", "drink water", "travel log",
        "reading", "7-habits", "weekly compass", "gita a day", "roulette", "back to work"],
    1: ["kindle", "libby", "readera", "google play books", "poetry foundation", "audible", "storytel", "google keep", "simplenote",
        "notion", "day one", "daylio", "bearable", "how we feel", "down dog", "yoga with adriene", "unsplash", "google photos",
        "bbc earth", "alltrails", "scholar", "calendar", "files", "settings", "calculator", "camera", "weather", "phone",
        "contacts", "messages", "video recording", "cal ai", "zepp", "railone", "m-indicator", "gpay", "phonepe", "paytm", "rapido", "google maps"],
    2: ["sudoku", "vscode", "github", "vercel", "davinci resolve", "gmail", "chatgpt", "claude", "gemini", "perplexity", "copilot", "medium", "substack", "wikipedia", "signal"],
    3: ["chrome", "brave", "duckduckgo", "linkedin", "whatsapp", "telegram", "messenger", "imessage", "slack", "teams", "discord",
        "youtube", "pinterest", "amazon", "flipkart", "myntra", "ajio", "blinkit", "swiggy", "zomato", "play store", "app store"],
    4: ["google news", "inshorts", "ndtv", "bbc news", "reddit", "facebook", "netflix", "prime video", "hotstar", "sonyliv",
        "zee5", "mx player", "disney+", "apple tv", "hbo max", "hulu", "crunchyroll"],
    5: ["instagram", "tiktok", "snapchat", "x", "bgmi", "cod mobile", "free fire", "clash royale"],
}
QUAD2_SKIP = ["sleep"]
_q2 = {app: w for w, apps in QUAD2_WEIGHTS.items() for app in apps}
assert len(_q2) == sum(map(len, QUAD2_WEIGHTS.values())), "an app is in two quad 2 tiers"
assert set(_q2) | set(QUAD2_SKIP) == set(APPS), ("quad 2 weight missing or unknown app:", set(APPS) ^ (set(_q2) | set(QUAD2_SKIP)))
for _app, _w in _q2.items():
    _al, _url, _default, _sup = APPS[_app]
    APPS[_app] = (_al, _url, _default, _sup + [f"quad2_w{_w}"])

# (app, activity) -> specific URL, when it differs from the app's home page
URL_OVERRIDES = {
    ("instagram", "short_videos"): "https://www.instagram.com/reels/",
    ("instagram", "intense_convo"): "https://www.instagram.com/direct/inbox/",
    ("youtube", "short_videos"): "https://www.youtube.com/shorts",
    ("reddit", "news"): "https://www.reddit.com/r/news/",
    ("youtube", "nature_sounds"): "https://www.youtube.com/results?search_query=nature+sounds+relaxing",
    ("youtube", "nature_visuals"): "https://www.youtube.com/results?search_query=slow+nature+scenery+no+talking",
    ("youtube", "relaxation"): "https://www.youtube.com/results?search_query=guided+relaxation",
    ("youtube", "stretching"): "https://www.youtube.com/results?search_query=gentle+stretching+yoga",
    ("youtube", "meditation"): "https://www.youtube.com/results?search_query=guided+meditation+body+scan",
    ("youtube", "calm_music"): "https://www.youtube.com/results?search_query=calming+instrumental+music",
    ("spotify", "nature_sounds"): "https://open.spotify.com/search/nature%20sounds",
    ("spotify", "sleep_audio"): "https://open.spotify.com/search/sleep%20stories",
}


# Android app only: which installed app to open (the first one found; none installed -> the link opens instead)
ANDROID_PACKAGES = {
    "instagram": ["com.instagram.android"], "youtube": ["com.google.android.youtube"], "tiktok": ["com.zhiliaoapp.musically"], "snapchat": ["com.snapchat.android"],
    "whatsapp": ["com.whatsapp", "com.whatsapp.w4b"], "gmail": ["com.google.android.gm"], "slack": ["com.Slack"], "teams": ["com.microsoft.teams"],
    "telegram": ["org.telegram.messenger"], "discord": ["com.discord"], "messenger": ["com.facebook.orca"], "signal": ["org.thoughtcrime.securesms"],
    "chrome": ["com.android.chrome"], "brave": ["com.brave.browser"], "duckduckgo": ["com.duckduckgo.mobile.android"],
    "reddit": ["com.reddit.frontpage"], "x": ["com.twitter.android"], "linkedin": ["com.linkedin.android"], "facebook": ["com.facebook.katana"],
    "google news": ["com.google.android.apps.magazines"], "inshorts": ["com.nis.app"], "ndtv": ["com.july.ndtv"], "bbc news": ["bbc.mobile.news.ww"],
    "netflix": ["com.netflix.mediaclient"], "prime video": ["com.amazon.avod.thirdpartyclient"], "hotstar": ["in.startv.hotstar"], "sonyliv": ["com.sonyliv"],
    "zee5": ["com.graymatrix.did"], "mx player": ["com.mxtech.videoplayer.ad"], "disney+": ["com.disney.disneyplus"], "apple tv": ["com.apple.atve.androidtv.appletv"],
    "hbo max": ["com.wbd.stream"], "hulu": ["com.hulu.plus"], "crunchyroll": ["com.crunchyroll.crunchyroid"],
    "bgmi": ["com.pubg.imobile"], "cod mobile": ["com.activision.callofduty.shooter"], "free fire": ["com.dts.freefireth", "com.dts.freefiremax"], "clash royale": ["com.supercell.clashroyale"],
    "chatgpt": ["com.openai.chatgpt"], "claude": ["com.anthropic.claude"], "gemini": ["com.google.android.apps.bard"], "perplexity": ["ai.perplexity.app.android"], "copilot": ["com.github.android"],
    "medium": ["com.medium.reader"], "substack": ["com.substack.app"], "wikipedia": ["org.wikipedia"], "kindle": ["com.amazon.kindle"],
    "amazon": ["in.amazon.mShop.android.shopping"], "flipkart": ["com.flipkart.android"], "myntra": ["com.myntra.android"], "ajio": ["com.ril.ajio"], "blinkit": ["com.grofers.customerapp"],
    "swiggy": ["in.swiggy.android"], "zomato": ["com.application.zomato"], "pinterest": ["com.pinterest"],
    "spotify": ["com.spotify.music"], "youtube music": ["com.google.android.apps.youtube.music"], "apple music": ["com.apple.android.music"],
    "calm": ["com.calm.android"], "headspace": ["com.getsomeheadspace.android"], "medito": ["meditofoundation.medito"], "insight timer": ["com.spotlightsix.zentimerlite2"],
    "libby": ["com.overdrive.mobile.android.libby"], "readera": ["org.readera"], "github": ["com.github.android"], "google play books": ["com.google.android.apps.books"], "audible": ["com.audible.application"], "storytel": ["grit.storytel.app"],
    "google keep": ["com.google.android.keep"], "simplenote": ["com.automattic.simplenote"], "notion": ["notion.id"], "day one": ["com.dayoneapp.dayone"],
    "daylio": ["net.daylio"], "bearable": ["com.bearable"], "how we feel": ["org.howwefeel.moodmeter"],
    "google photos": ["com.google.android.apps.photos"], "alltrails": ["com.alltrails.alltrails"], "down dog": ["com.downdogapp"], "forest": ["cc.forestapp"],
    "play store": ["com.android.vending"], "sudoku": ["com.cronoprice.sudoku"], "cal ai": ["com.viraldevelopment.calai"], "zepp": ["com.huami.watch.hmwatchmanager"],
    "railone": ["org.cris.aikyam"], "m-indicator": ["com.mobond.mindicator"], "gpay": ["com.google.android.apps.nbu.paisa.user"], "phonepe": ["com.phonepe.app"], "paytm": ["net.one97.paytm"],
    "rapido": ["com.rapido.passenger"], "google maps": ["com.google.android.apps.maps"], "gita a day": ["com.iskcon.shlokaplay"],
}
# Android app only: the phone's own app for these, whichever brand it is (an intent action, or a category of ACTION_MAIN)
ANDROID_INTENTS = {
    "phone": "android.intent.action.DIAL", "contacts": "android.intent.category.APP_CONTACTS", "messages": "android.intent.category.APP_MESSAGING",
    "clock": "android.intent.action.SHOW_ALARMS", "timer": "android.intent.action.SHOW_TIMERS", "camera": "android.media.action.STILL_IMAGE_CAMERA",
    "video recording": "android.media.action.VIDEO_CAMERA", "calculator": "android.intent.category.APP_CALCULATOR", "calendar": "android.intent.category.APP_CALENDAR",
    "weather": "android.intent.category.APP_WEATHER", "files": "android.intent.category.APP_FILES", "settings": "android.settings.SETTINGS",
}
# Android app only: the link itself matters for these (a chat, a mail address, a shared page), so it is opened inside the app
ANDROID_USE_LINK = ["whatsapp", "gmail", "telegram", "signal", "imessage", "headspace"]


if __name__ == "__main__":  # regenerate the app list of the website and the Android app
    import json
    from pathlib import Path
    out = {
        "activities": {k: {"label": l, "weight": w, "modes": m} for k, (l, w, m) in ACTIVITIES.items()},
        "apps": {k: {"aliases": a, "url": u, "default": d, "supports": sup} for k, (a, u, d, sup) in APPS.items()},
        "urlOverrides": {f"{a}|{b}": u for (a, b), u in URL_OVERRIDES.items()},
        "roulette": {"url": ROULETTE_URL, "clipboard": ROULETTE_CLIPBOARD, "morning": ROULETTE_MORNING_CLIPBOARD,
                     "delayMs": int(ROULETTE_DELAY_S * 1000), "copyActivities": ROULETTE_COPY_ACTIVITIES, "copyLists": ROULETTE_COPY_LISTS},
        "launchExtras": LAUNCH_EXTRAS,
        "quad2Default": QUAD2_DEFAULT,
        "doomscroll": {"activities": DOOMSCROLL_ACTIVITIES, "streak": DOOMSCROLL_STREAK},
        "nightMult": NIGHT_MULT,
        "android": {"packages": ANDROID_PACKAGES, "intents": ANDROID_INTENTS, "useLink": ANDROID_USE_LINK},
        "sessionDefaultMin": {**{app: OTT_DEFAULT_SESSION_MIN for app in OTT_APPS}, "back to work": WORK_DEFAULT_SESSION_MIN},
    }
    unknown = [a for a in [*ANDROID_PACKAGES, *ANDROID_INTENTS, *ANDROID_USE_LINK] if a not in APPS]
    assert not unknown, unknown
    for path in ("web/public/inventory.json", "mobile/assets/inventory.json"):  # the Android app starts with its copy and refreshes it online
        Path(__file__).parent.joinpath(path).write_text(json.dumps(out), encoding="utf-8")
    Path(__file__).parent.joinpath("mobile/assets/help.json").write_bytes(Path(__file__).parent.joinpath("web/content/help.json").read_bytes())
    print(f"wrote {len(out['activities'])} activities, {len(out['apps'])} apps")
