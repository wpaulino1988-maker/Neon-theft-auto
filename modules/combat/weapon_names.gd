class_name WeaponNames
## The one list of what every weapon is called in the game: the gun store, the HUD and the notices all
## read it here (WeaponDB). The ids, the files and the saves keep the old names, so nothing else has to
## change when a name does. Parodies only: no real maker and no model number (tests/weapon_names_audit).

const OF := { # id: [name, the line under it]
	"fists": ["Bare Hands", "Factory issue. No refunds."],
	"frag_grenade": ["Pull-and-Pray Grenade", "The pin is the part you keep."],
	# Bullpups
	"gun_bullpup_famas_f1": ["Faux-Mas Croissant", "Flaky, French and gone by noon."],
	"gun_bullpup_fn_f2000": ["FM Futuro Flop", "The future, as seen from the past."],
	"gun_bullpup_fn_p90": ["FM Pea Shooter Deluxe", "Holds more than your storage unit."],
	"gun_bullpup_iwi_tavor_x95": ["Favor", "Someone will ask you for one."],
	"gun_bullpup_qbz95": ["Noreturn Bullpoop", "All sales final. It's in the name."],
	"gun_bullpup_sa80_l85a2": ["Enfailed Queue Jumper", "Says sorry after every shot."],
	"gun_bullpup_steyr_aug": ["Stare Awkward", "Looks at you first."],
	"gun_bullpup_vhs2": ["Betamaxx", "It was the better format."],
	# Marksman and battle rifles
	"gun_dmr_dragunov_svd": ["Drag-Enough", "Heavy? You get used to it."],
	"gun_dmr_fn_fal": ["FM Fail", "Right arm sold separately."],
	"gun_dmr_hk_g3a3": ["Heckler & Kooky Classic", "Your shoulder will write a review."],
	"gun_dmr_m21_wood": ["Springfailed Walnut", "Finished in genuine coffee table."],
	"gun_dmr_mk14_ebr": ["Old Wise Guy", "Gives advice nobody asked for."],
	"gun_dmr_scar_h_mk17": ["FM Scarred Heavy", "The big one. The other one is lighter."],
	"gun_dmr_sr25_m110": ["Nightmare Knees", "Best used lying down."],
	"gun_dmr_vss_vintorez": ["Winter Whisper", "The neighbors never complained."],
	# Classic pistols
	"gun_hist_browning_hipower": ["Browned-Off Low Power", "Grandpa's. He wants it back."],
	"gun_hist_luger_p08": ["Loser", "Finished second. Twice."],
	"gun_hist_makarov_pm": ["Mack-Or-Off", "Small, red and always in a mood."],
	"gun_hist_mauser_c96": ["Mouser Broomstick", "Also sweeps."],
	"gun_hist_nambu_type14": ["Numb-Boo", "You won't feel your thumb either."],
	"gun_hist_tokarev_tt33": ["Token Rev", "Good for one ride."],
	"gun_hist_walther_p38": ["Wallet", "It's empty when you need it."],
	"gun_hist_welrod_mk2": ["Well-Rude", "Interrupts very quietly."],
	# Machine guns
	"gun_hmg_browning_m2hb": ["Browned-Off Ma", "Never raise your voice at Ma."],
	"gun_lmg_m134_minigun": ["Maxi-Bill", "Costs a used car every ten seconds."],
	"gun_lmg_m249_saw": ["FM See-Saw", "Goes up. Comes down. Goes up."],
	"gun_lmg_m60e4": ["The Hog Tie", "Eats belts. Suspenders too."],
	"gun_lmg_mg42": ["Mouser Zipper", "Sounds like very angry pants."],
	"gun_lmg_pkm": ["Clashnikov Peckham", "It has a mate who can get you one."],
	"gun_lmg_rpk74_drum": ["Clashnikov Drum Solo", "Goes on longer than anyone wanted."],
	"gun_lmg_stoner_mk23": ["Stoned", "Runs all day. Forgets why."],
	# Launchers
	"gun_lnch_at4_cs": ["Sob Tube", "Used once. Regretted forever."],
	"gun_lnch_china_lake": ["Fine China Break", "You break it, you bought it."],
	"gun_lnch_fim92_stinger": ["The Stinker", "Follows the heat. Like your ex."],
	"gun_lnch_m202_flash": ["Flash in the Pan", "Four tries to get it right."],
	"gun_lnch_m79_thumper": ["Bambi's Friend", "Thump. Then no more forest."],
	"gun_lnch_milkor_mgl": ["Milker", "Six fresh deliveries every morning."],
	"gun_lnch_panzerfaust_60": ["Pants-a-Fire", "Liar's rocket. Stand well back."],
	"gun_lnch_rpg7": ["Role-Playing Game", "Roll for damage."],
	# Machine pistols
	"gun_mp_aps_stechkin": ["Stretchkin", "One size sprays all."],
	"gun_mp_beretta_93r": ["Bereft-a Tantrum", "Three words at a time."],
	"gun_mp_glock_18c": ["Clock Overtime", "Time and a half on every trigger pull."],
	"gun_mp_mauser_m712": ["Mouser Fast Broom", "Sweeps twice as fast."],
	"gun_mp_micro_uzi": ["Teeny Doozy", "Fits in a lunch box. Ruins lunch."],
	"gun_mp_pp2000": ["Pee-Pee Millennium", "The factory still doesn't get it."],
	"gun_mp_skorpion_vz61": ["Scorpio", "Loyal, jealous, bad with money."],
	"gun_mp_steyr_tmp": ["Stare Temp", "Here until they find someone better."],
	# Modern pistols
	"gun_pistol_beretta_m92fs": ["Bereft-a Movie Cop", "Jumps sideways in slow motion."],
	"gun_pistol_cz75_shadow": ["Czech's in the Mail", "Any day now. Promise."],
	"gun_pistol_desert_eagle_50": ["Dessert Eagle", "Always room for one more."],
	"gun_pistol_fn_fiveseven": ["FM Five O'Clock", "It's that time somewhere."],
	"gun_pistol_glock_17": ["Clock", "Right twice a day."],
	"gun_pistol_hk_usp_tactical": ["Heckler & Kooky Parcel", "Left with a neighbor."],
	"gun_pistol_m1911a1": ["Dolt Government", "Slow, heavy and still in office."],
	"gun_pistol_sig_p226": ["Sigh Sour", "Not angry. Just disappointed."],
	# Revolvers
	"gun_rev_chiappa_rhino_60ds": ["Cheap-a Rhino", "Charges at everything. Extra, too."],
	"gun_rev_colt_python_357": ["Dolt Pie-Thon", "Six slices. No sharing."],
	"gun_rev_manurhin_mr73": ["Manhurtin' Monsieur", "Rude, but with an accent."],
	"gun_rev_mateba_unica6": ["My Tuba Unique", "Loud, brass and hard to carry."],
	"gun_rev_ruger_gp100": ["Rugger Family Doctor", "Take two and don't call."],
	"gun_rev_sw_model29_44": ["Myth & Lesson Lucky", "Well, do you?"],
	"gun_rev_sw_model500": ["Myth & Lesson Wrist-Ender", "Comes with a free sling."],
	"gun_rev_taurus_raging_bull": ["Tortoise Mild Annoyance", "Slow to anger. Then loud."],
	# Assault rifles
	"gun_rifle_ak47_akm": ["Clashnikov", "Works in mud, sand and soup."],
	"gun_rifle_ak74m": ["Clashnikov Remix", "Same song, more plastic."],
	"gun_rifle_cz_bren2": ["Czech Your Brain", "Read the manual this time."],
	"gun_rifle_galil_arm": ["Gullible", "Believes every word you say."],
	"gun_rifle_hk416d": ["Heckler & Kooky Deluxe", "Same thing with a nicer receipt."],
	"gun_rifle_m4a1_sopmod": ["Dolt Add-Ons Edition", "Every rail is another payment."],
	"gun_rifle_scar_l_mk16": ["FM Scarred Light", "Now with fewer calories."],
	"gun_rifle_sig_sg550": ["Sigh Yodel", "Neutral until you load it."],
	# Shotguns
	"gun_sg_aa12_auto": ["Double-A Battery", "Not included. Kidding, it is."],
	"gun_sg_benelli_m4": ["Vermicelli", "Best served al dente."],
	"gun_sg_beretta_686_ou": ["Bereft-a Clay Pigeon", "The pigeon had a family."],
	"gun_sg_browning_auto5": ["Browned-Off Humpback", "Posture is not its thing."],
	"gun_sg_coach_sawed_off": ["Coach Class", "No legroom at all."],
	"gun_sg_fostech_origin12": ["Faux-Tech Origin Story", "Every villain has one."],
	"gun_sg_franchi_spas12": ["Frenchie Spa Day", "You'll feel lighter afterwards."],
	"gun_sg_ithaca_m37": ["Itchy-Ka", "Scratch where it says."],
	"gun_sg_keltec_ksg": ["Hell-Tech Two-Tube", "Twice the tubes. Half the sense."],
	"gun_sg_mossberg_590a1": ["Mossburger", "With everything. Hold the onions."],
	"gun_sg_remington_870_tact": ["Rummington Pump", "Smells faintly of the holidays."],
	"gun_sg_saiga_12k": ["Clashnikov Saga", "Ten parts. Ends on a cliffhanger."],
	"gun_sg_six12_revolver": ["Half Dozen", "Eggs not included."],
	"gun_sg_striker12": ["On Strike", "Works when the union says so."],
	"gun_sg_usas12": ["Day-Woo Overkill", "Subtle as a parade."],
	"gun_sg_winchester_1897_trench": ["Whinechester Trench Coat", "Two kids stand inside it."],
	# Submachine guns
	"gun_smg_bt_mp9": ["Bruised & Thumped", "That's you, not them."],
	"gun_smg_cz_scorpion_evo3": ["Czech Engine Light", "It's on. It's always on."],
	"gun_smg_hk_mp5a3": ["Heckler & Kooky Star", "You've seen it in everything."],
	"gun_smg_hk_mp7a1": ["Heckler & Kooky Sequel", "Not as good as the first."],
	"gun_smg_imi_uzi": ["Doozy", "That was one."],
	"gun_smg_kriss_vector": ["Criss-Cross Applesauce", "Sit down. Hands where I can see them."],
	"gun_smg_pp19_bizon": ["Buy-One Bison", "Get one herd free."],
	"gun_smg_sig_mpx": ["Sigh Empty-X", "Check the magazine again."],
	# Sniper rifles
	"gun_sniper_ai_awm": ["Inaccuracy International", "Close enough is their motto."],
	"gun_sniper_barrett_m82a1": ["Bare-It", "Heard two counties over."],
	"gun_sniper_cheytac_m200": ["Cheap Tack Long Goodbye", "They get it before they hear it."],
	"gun_sniper_mcmillan_tac50": ["McMillions", "One shot, one mortgage."],
	"gun_sniper_orsis_t5000": ["Or-Else", "The other option was a letter."],
	"gun_sniper_remington_m24": ["Rummington Patience", "Good things come to those who wait."],
	"gun_sniper_remington_msr": ["Rummington Manufacturer's", "Suggested retail price: too much."],
	"gun_sniper_steyr_scout": ["Stare Scout", "Also sells cookies."],
	# Old West
	"gun_west_buntline_special": ["Dolt Long Story", "Takes a while to get out."],
	"gun_west_colt_walker_1847": ["Dolt Dog Walker", "Four pounds of barking."],
	"gun_west_henry_1860": ["Hungry Hank", "Sixteen courses, all brass."],
	"gun_west_remington_1858": ["Rummington Antique", "The dust is original."],
	"gun_west_sharps_1874": ["Sharpish", "Be back by sundown. Sharpish."],
	"gun_west_spencer_1860": ["Dispenser", "Insert coins in the butt end."],
	"gun_west_volcanic_pistol": ["Mild Indigestion", "Erupts now and then."],
	"gun_west_winchester_1873": ["Whinechester Won't Stop", "It won the West and won't let it go."],
	# Second World War
	"gun_ww2_arisaka_type99": ["Harry's Soccer", "Comes with a tiny bicycle stand."],
	"gun_ww2_bren_mk1": ["Brenda", "Do not touch her tea."],
	"gun_ww2_browning_bar": ["Browned-Off Bar Tab", "Heavier every time you look."],
	"gun_ww2_dp27": ["Deep Pan Pizza", "Forty-seven toppings."],
	"gun_ww2_gewehr_43": ["Gee, Where?", "Over there. No, there."],
	"gun_ww2_kar98k": ["Kar Won't Start", "Turn the bolt and try again."],
	"gun_ww2_lee_enfield_no4": ["Lee Enfailed", "Tried its best. Bless it."],
	"gun_ww2_m1_carbine": ["Carb-Ine", "Low carb. High caliber."],
	"gun_ww2_m1_garand": ["Grand Piano", "Mind your thumb. Listen for the ping."],
	"gun_ww2_m3_grease_gun": ["Greasy Spoon", "Open all night. Ask no questions."],
	"gun_ww2_mosin_nagant_pu": ["Mosey 'n' Forget It", "Sold by the crate."],
	"gun_ww2_mp40": ["Empty Forty", "Best poured slowly."],
	"gun_ww2_ppsh41": ["Pa-Pa-Shush", "It will not shush."],
	"gun_ww2_sten_mk2": ["Stench", "Made of pipe and hope."],
	"gun_ww2_svt40": ["Token Rev Senior", "Same family. More opinions."],
	"gun_ww2_thompson_m1928": ["Tommy's Typing Lesson", "Seven hundred words a minute."],
	# Specials
	"gun_pistol_9mm_extra": ["Generic Brand Pistol", "Compare with the leading brand."],
	"gun_pistol_type64_compact": ["Pocket Lint", "Always in there somewhere."],
	"gun_rifle_ar15_anime": ["Senpai Noticed You", "Now run."],
	"gun_shotgun_double_barrel": ["Two for Tuesday", "Every day except Monday."],
	"gun_shotgun_single_barrel": ["One and Done", "Commit to it."],
}
## What the shop calls the ammunition: a kind of gun shares one supply, and real ones carry makers' names.
const AMMO := {
	"sidearms": "handgun rounds", "smgs": "submachine gun rounds", "shotguns": "shotgun shells", "rifles": "rifle rounds",
	"snipers": "long-range rounds", "heavy": "belts", "ordnance": "things that go boom",
}


static func of(id: String, otherwise := "") -> String:
	return str(OF[id][0]) if OF.has(id) else otherwise


static func line(id: String) -> String:
	return str(OF[id][1]) if OF.has(id) else ""


static func ammo(slot_category: String) -> String:
	return str(AMMO.get(slot_category, "rounds"))
