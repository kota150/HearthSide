"""Plays the addon in a stand-in client (tests/mockwow.lua) under WoW's Lua version.
    python3 -m venv .venv && .venv/bin/pip install lupa pillow && .venv/bin/python tests/run_tests.py"""
import sys, traceback
from harness import Client
tests = []
def test(f): tests.append(f); return f
def eq(a, b): assert a == b, '%r != %r' % (a, b)
def has(text, part): assert part in text, '%r not in %r' % (part, text)
def lacks(text, part): assert part not in text, '%r in %r' % (part, text)

def alt(guid, first, last='Ironwood', level=20, cls='ROGUE', race='Gnome', extra=''):
    return '''NS.db.characters[%r]={name=%r,class=%r,race=%r,raceID=7,sex=2,level=%d,faction="Alliance",ruleset="Normal",gold=1000,itemLevel=20,seen=NS.Now()-86400,
      rested={percent=10,inInn=true,seen=NS.Now()},bags={items={[2589]=7},seen=NS.Now()},freeSlots=20}; do local c=NS.db.characters[%r]; %s end NS.Changed(); run(.2);''' % (guid, first + ' ' + last, cls, race, level, guid, extra)
CAST = ('S={}; function slotFor(g) for _,f in ipairs(frames) do if (f.actor or rawget(f,"figure")) and f.guid==g and f:IsVisible() then return f end end end;'
        'function who() local t={}; for _,f in ipairs(frames) do if (f.actor or rawget(f,"figure")) and f.guid and f:IsVisible() then t[#t+1]=f.guid end end return table.concat(t," ") end;'
        'function texts() local t={}; local function go(o) if not o.shown then return end if o.kind=="FontString" and o.text then t[#t+1]=o.text end for _,k in ipairs(o.kids) do go(k) end end;'
        ' for _,n in ipairs({"HearthSideWindow","HearthSideGathering","HearthSideNotes","HearthSideFarmList"}) do if _G[n] then go(_G[n]) end end return table.concat(t,"\\n") end;'
        'function button(label) for i=#frames,1,-1 do local f=frames[i]; if f:IsVisible() and rawget(f,"Text") and f.Text.text==label then return f end end end;'
        'function grid(id) for _,f in ipairs(frames) do if f:IsVisible() and rawget(f,"stack") and f.stack.id==id then return f end end end;'
        'function cell(id) for _,f in ipairs(frames) do if f.kind=="ItemButton" and f:IsVisible() and rawget(f,"item")==id then return f end end end;')
def client(*alts, setup='', **k):
    c = Client(setup, **k); c(CAST)
    for a in alts: c(a)
    return c
BO = alt('P-bo', 'Bo')

# The alt list and what's recorded ------------------------------------------------------------------------------------------
@test
def same_first_name_stays_separate():
    c = client(); c.reload('ME={guid="Player-1-02",first="Anna",last="Fairweather",class="ROGUE",race="Gnome",sex=2,level=20}'); c(CAST)
    eq(c.get('#NS.Characters()'), 2)
    c('slash(""); run(1)'); t = c.get('texts()'); has(t, 'Anna Ironwood'); has(t, 'Anna Fairweather'); has(t, 'Level 42 Mage'); has(t, 'Bank: never opened'); has(t, 'Total ')
    c('slash("camp"); run(1)'); t = c.get('texts()'); has(t, 'Anna|r\n|cff3fc7ebIronwood'); has(t, 'Anna (you)|r\n|cfffff468Fairweather')

@test
def bags_bank_and_last_bank_bag():
    c = client(setup='BAGS[6]={size=4,{id=2589,n=8}}; BAGS[14]={size=4,{id=2840,n=3}}; BAGS[-1]={size=4,{id=12}}; BAGS[5]={size=4,{id=765,n=9}}')
    eq(c.get('NS.me.bank'), None); eq(c.get('NS.me.bags.items[2589]'), 32); eq(c.get('NS.me.bags.items[765]'), 9)
    c('BANKOPEN=true; fire("BANKFRAME_OPENED"); run(1)'); eq(c.get('NS.me.bank.items[2589]'), 8); eq(c.get('NS.me.bank.items[2840]'), 3); eq(c.get('NS.me.bank.items[12]'), None)
    c('fire("BANKFRAME_CLOSED"); BANKOPEN=false; fire("BAG_UPDATE_DELAYED"); run(1)'); eq(c.get('NS.me.bank.items[2840]'), 3)
    eq(c.get('NS.me.freeSlots'), 15)

@test
def item_level_follows_a_swap():
    c = client(); eq(c.get('NS.me.itemLevel'), 31)
    c('ILVL=33.9; GEAR[2]=1206; fire("PLAYER_EQUIPMENT_CHANGED",2); run(1)'); eq(c.get('NS.me.itemLevel'), 33); has(c.get('NS.me.gear[2]'), 'item:1206')

@test
def inventory_filters_and_search():
    c = client(BO, setup='BAGS[6]={size=4,{id=2589,n=8}}'); c('BANKOPEN=true; fire("BANKFRAME_OPENED"); run(1)')
    c('slash("search linen"); run(1)'); eq(c.get('cell(2589).count'), 47); eq(c.get('cell(2770)'), None)
    tip = c.get('enter(cell(2589))'); has(tip, '32 bags, 8 bank'); has(tip, '7 bags'); has(tip, 'Bo Ironwood')
    has(c.get('texts()'), 'Open the bank once on: Bo Ironwood')
    c('NS.UI.where="bank"; NS.UI.Refresh()'); eq(c.get('cell(2589).count'), 8)
    c('NS.UI.who="P-bo"; NS.UI.box:SetText(""); NS.UI.Refresh()'); has(c.get('texts()'), 'Open the bank once on this character.'); eq(c.get('cell(2589)'), None)

@test
def hide_and_forget():
    c = client(BO); c('slash(""); run(1); for _,f in ipairs(frames) do if rawget(f,"guid")=="P-bo" and f:IsVisible() then f:Click("RightButton") break end end')
    c('MENU["Hide"](); run(.5)'); lacks(c.get('texts()'), 'Bo Ironwood')
    c('NS.UI.Open("settings"); run(.5)'); has(c.get('texts()'), 'Bo Ironwood'); c('button("Show"):Click(); run(.5)'); eq(c.get('NS.db.characters["P-bo"].hidden'), None)
    c('NS.UI.OpenCharacter("P-bo"); run(.5); slash("forget Bo Ironwood"); run(.5)'); eq(c.get('NS.db.characters["P-bo"]'), None); eq(c.get('NS.UI.view'), 'alts')
    c('slash("forget Anna Ironwood"); run(.5)'); eq(c.get('NS.me==NS.db.characters[NS.guid]'), True)

@test
def character_page():
    c = client(BO); c('NS.UI.OpenCharacter("P-bo"); run(1)'); t = c.get('texts()')
    for s in ('Bo Ironwood', 'Level 20 Rogue, played yesterday', 'Next gathering spot: Capital city square', '1 of 2 characters at level 40'): has(t, s)
    c('NS.UI.Open("bank","P-bo")'); has(c.get('texts()'), 'Open the bank once on this character.'); lacks(c.get('texts()'), 'Empty.')
    c('button("All characters"):Click()'); eq(c.get('NS.UI.view'), 'alts')

# Recipe tooltips -------------------------------------------------------------------------------------------------------------
def tip(c, id): return c.get('(function() GameTooltip:SetOwner(UIParent); GameTooltip:SetItemByID(%d); return table.concat(GameTooltip.lines,"\\n") end)()' % id)
@test
def recipe_tooltips():
    tailor = lambda rank, scanned, known='': 'c.professions={[197]={name="Tailoring",rank=%d,max=225,primary=true,scanned=%s,recipes={%s}}}' % (rank, scanned, known)
    c = client(alt('P-a', 'Ada', extra=tailor(200, 1, '[2389]="Red Linen Robe"')), alt('P-b', 'Ben', extra=tailor(10, 1)), alt('P-c', 'Cy', extra=tailor(200, 1)), alt('P-d', 'Dee', extra=tailor(200, 'nil')),
               alt('P-e', 'Eve', extra=tailor(200, 1) + ' c.faction="Horde"'), alt('P-f', 'Fin', extra=tailor(200, 1) + ' c.hidden=true'))
    r = c.get('NS.RecipeByItem(2598)'); eq(r.skill, 197); known = 'NS.db.characters["P-a"].professions[197].recipes={[%d]="x"}' % r.spell; c(known)
    t = tip(c, 2598)
    for name, status in (('Ada', 'Known'), ('Ben', 'Needs %d (has 10)' % r.rank), ('Cy', 'Can learn'), ('Dee', 'Not scanned'), ('Anna', 'Not scanned')): has([l for l in t.split('\n') if name in l][0], status)
    lacks(t, 'Eve'); lacks(t, 'Fin'); c('NS.db.settings.itemCounts=false'); lacks(tip(c, 2589), 'Ada'); lacks(tip(c, 8953), 'alt')
    c('TOOLTIP={{leftText="Requires Tailoring (150)"}}'); t = tip(c, 99999); has(t, 'Can learn'); has(t, 'Needs 150 (has 10)')
    c('TOOLTIP=nil; NS.db.settings.recipeTooltip=false'); lacks(tip(c, 2598), 'Ada')
    c = client(BO, setup='ME.professions={}'); has(tip(c, 2598), 'No alt has Tailoring')

@test
def scanning_a_profession():
    c = client(); c('TRADE={skill=197,recipes={[11]=true,[12]=false}}; fire("TRADE_SKILL_SHOW"); run(1)')
    eq(c.get('NS.me.professions[197].recipes[11]'), 'Recipe 11'); eq(c.get('NS.me.professions[197].recipes[12]'), None)
    c('TRADE={skill=333,linked=true,recipes={[13]=true}}; fire("TRADE_SKILL_SHOW"); run(1)'); eq(c.get('NS.me.professions[333].scanned'), None)
    r = c.get('NS.RecipeByItem(2598)').spell; c('fire("NEW_RECIPE_LEARNED",%d)' % r); assert c.get('NS.me.professions[197].recipes[%d]' % r)

# Quick mail --------------------------------------------------------------------------------------------------------------------
@test
def split_a_stack_and_send():
    c = client(BO); c('openMailbox(); slotFor("P-bo"):Click(); SHIFT=true; grid(2589):Click(); SHIFT=nil'); eq(c.get('SPLIT[1]'), 20)
    c('SPLIT[2].SplitStack(SPLIT[2],3); button("3. Fill"):Click(); run(3)'); has(c.get('texts()'), 'Check the letter'); eq(c.get('SendMailNameEditBox:GetText()'), 'Bo Ironwood'); eq(c.get('#SENTMAIL'), 0)
    has(c.get('texts()'), '1 item, postage'); c('button("4. Send"):Click(); run(2)')
    eq(c.get('#SENTMAIL'), 1); eq(c.get('SENTMAIL[1].items[1][1]'), 2589); eq(c.get('SENTMAIL[1].items[1][2]'), 3); eq(c.get('BAGS[0][2].n'), 17)
    eq(c.get('NS.db.characters["P-bo"].inMail.items[2589]'), 3); eq(c.get('NS.Signs(NS.db.characters["P-bo"],"P-bo").mail'), True)
    c.reload('ME={guid="P-bo",first="Bo",last="Ironwood",class="ROGUE",race="Gnome",level=20}'); eq(c.get('NS.me.inMail'), None); eq(c.get('#NS.me.mailbox.letters'), 1)

@test
def fifteen_items_make_two_letters():
    c = client(BO, setup='BAGS[1]={size=0}; BAGS[0]={size=16}; for i=1,15 do BAGS[0][i]={id=2589,n=20} end'); c('openMailbox(); slotFor("P-bo"):Click(); for _,s in ipairs(NS.Mail.Stacks()) do NS.Mail.Toggle(s) end')
    has(c.get('texts()'), 'Letter 1 of 2'); c('button("3. Fill"):Click(); run(2); button("4. Send"):Click(); run(2)'); eq(c.get('#SENTMAIL[1].items'), 12)
    has(c.get('texts()'), 'Press Fill for the next letter'); c('button("3. Fill"):Click(); run(2); button("4. Send"):Click(); run(2)'); eq(c.get('#SENTMAIL[2].items'), 3)
    eq(c.get('NS.db.characters["P-bo"].inMail.items[2589]'), 300)

@test
def unmailable_things_never_show():
    c = client(BO); c('openMailbox()'); eq([c.get('grid(%d)' % i) for i in (6948, 5350, 12)], [None] * 3); assert c.get('grid(858)')

@test
def failures_are_not_recorded():
    c = client(BO); c('openMailbox(); slotFor("P-bo"):Click(); grid(858):Click(); button("3. Fill"):Click(); run(2); REFUSE=true; button("4. Send"):Click(); run(2)')
    eq(c.get('NS.db.characters["P-bo"].inMail'), None); has(c.get('texts()'), "didn't send"); eq(c.get('BAGS[0][4].id'), 858)
    c = client(BO, setup='NOSPLIT=true'); c('openMailbox(); slotFor("P-bo"):Click(); NS.Mail.Select(NS.Mail.Stacks()[1],3); NS.Mail.Fill(); run(8)'); has(c.get('NS.Mail.status'), "didn't split"); eq(c.get('NS.Mail.busy'), None); eq(c.get('CURSOR'), None)
    c = client(BO, setup='BAGS[0].size=6; BAGS[1]={size=0}'); c('openMailbox(); slotFor("P-bo"):Click(); NS.Mail.Select(NS.Mail.Stacks()[1],3); NS.Mail.Fill(); run(2)'); has(c.get('NS.Mail.status'), 'Free up 1 bag slot'); eq(c.get('BAGS[0][2].n'), 20)
    c = client(BO, setup='ITEMS[858].unmailable=true'); c('openMailbox(); slotFor("P-bo"):Click(); grid(858):Click(); NS.Mail.Fill(); run(2)'); has(c.get('NS.Mail.status'), "can't be mailed"); eq(c.get('CURSOR'), None); eq(c.get('BAGS[0][4].locked'), None); c('ITEMS[858].unmailable=nil')
    c = client(BO); c('openMailbox(); slotFor("P-bo"):Click(); NS.Mail.Select(NS.Mail.Stacks()[1],3); NS.Mail.Fill(); closeMailbox(); run(5)'); eq(c.get('NS.Mail.busy'), None)

@test
def editing_after_fill_needs_another_fill():
    c = client(BO); c('openMailbox(); slotFor("P-bo"):Click(); grid(858):Click(); button("3. Fill"):Click(); run(2)'); eq(c.get('button("4. Send"):IsEnabled()'), True)
    c('grid(2770):Click()'); eq(c.get('button("4. Send"):IsEnabled()'), False); c('NS.Mail.Send(); run(1)'); eq(c.get('#SENTMAIL'), 0)

# The Gathering -----------------------------------------------------------------------------------------------------------------------
@test
def dropping_an_item_picks_both():
    c = client(BO); c('openMailbox(); C_Container.PickupContainerItem(0,4); slotFor("P-bo").scripts.OnReceiveDrag(slotFor("P-bo"))')
    eq(c.get('NS.Mail.target'), 'P-bo'); eq(c.get('NS.Mail.selected[4].id'), 858); eq(c.get('CURSOR'), None)

@test
def opens_anywhere_and_at_the_mailbox():
    horde = alt('P-h', 'Hugo', race='Orc', extra='c.faction="Horde"')
    c = client(BO, horde); c('slash("camp"); run(1)'); t = c.get('texts()'); has(c.get('who()'), 'P-h'); lacks(t, '3. Fill')
    c('openMailbox()'); t = c.get('texts()'); has(t, '3. Fill'); lacks(c.get('who()'), 'P-h'); eq(c.get('(select(2,NS.Gathering.win:GetPoint(1)))==MailFrame'), True)
    c('OpenMailFrame:Show()'); eq(c.get('(select(2,NS.Gathering.win:GetPoint(1)))==OpenMailFrame'), True); c('OpenMailFrame:Hide()')
    c('closeMailbox()'); eq(c.get('NS.Gathering.IsOpen()'), True); lacks(c.get('texts()'), '3. Fill'); has(c.get('who()'), 'P-h')
    c('slotFor("P-h"):Click(); run(.5)'); eq(c.get('NS.UI.guid'), 'P-h'); c('slash("camp"); openMailbox()'); eq(c.get('NS.Gathering.IsOpen()'), True); c('closeMailbox()'); eq(c.get('NS.Gathering.IsOpen()'), False)
    c('NS.db.settings.mailPanel=false; openMailbox()'); eq(c.get('NS.Gathering.IsOpen()'), False); c('HearthSideMailTab:Click(); run(.5)'); eq(c.get('NS.Gathering.IsOpen()'), True); eq(c.get('#MailFrame.Tabs'), 2)

@test
def pages_of_six_recent_first():
    c = client(*[alt('P-%02d' % i, 'Alt%s' % chr(65 + i), level=50 - i) for i in range(11)]); c('NS.db.characters["P-09"].lastMailed=5; openMailbox()')
    eq(c.get('who()').split()[:3], ['Player-1-01', 'P-09', 'P-00']); eq(len(c.get('who()').split()), 6)
    c('NS.Gathering.host.next:Click(); run(1)'); eq(len(c.get('who()').split()), 6); eq(c.get('NS.Gathering.host.next:IsEnabled()'), False)
    c('NS.Gathering.host.prev:Click()'); has(c.get('who()'), 'Player-1-01')
    c('n=0; for _,g in ipairs(NS.Gathering.Cast()) do n=n+1 end'); eq(c.get('n'), 12)

@test
def signs():
    c = client(alt('P-r', 'Rest', extra='c.rested.percent=100'), alt('P-m', 'Mail', extra='c.mailbox={letters={NS.Now()+86400*2+50}}'), alt('P-l', 'Late', extra='c.mailbox={letters={NS.Now()+86400*20}}'),
               alt('P-b', 'Bags', extra='c.freeSlots=2'), alt('P-x', 'Max', level=60, extra='c.rested.percent=100'))
    sign = lambda g, k: bool(c.get('NS.Signs(NS.db.characters["%s"],"%s").%s' % (g, g, k)))
    eq([sign('P-r', 'asleep'), sign('P-x', 'asleep'), sign('P-m', 'red'), sign('P-l', 'red'), sign('P-l', 'mail'), sign('P-b', 'bags')], [True, False, True, False, True, True])
    c('NS.db.settings.style="models"; slash("camp"); run(5)'); eq(c.get('slotFor("P-r").actor.anim'), 100); eq(c.get('slotFor("P-x").actor.anim'), 0)
    c('slotFor("P-r"):Click(); run(4)'); eq(c.get('slotFor("P-r").actor.anim'), 0)  # woken, and it stays awake
    has(c.get('enter(slotFor("P-m"))'), 'expires in 2 days')

@test
def spots_unlock_and_stay():
    c = client(setup='ME.level=19'); eq(c.get('NS.Gathering.Spot().key'), 'campfire'); c('ME.level=20; fire("PLAYER_LEVEL_UP",20)'); eq(c.get('NS.Gathering.Spot().key'), 'inn'); has(c.get('table.concat(PRINTED,"")'), 'Inn common room')
    c(alt('P-z', 'Zed', level=40) + 'ME.level=40; fire("PLAYER_LEVEL_UP",40)'); eq(c.get('NS.Gathering.Spot().key'), 'city')
    c('NS.db.settings.spot="campfire"'); c.reload(); c(CAST); eq(c.get('NS.Gathering.Spot().key'), 'campfire')
    c('NS.db.settings.spot="auto"; NS.Forget("P-z")'); c.reload('ME.level=40'); eq(c.get('NS.Gathering.Spot().key'), 'city')
    c = client(setup='ME.level=19'); c(CAST); c('NS.UI.Open("settings"); run(.5)'); has(c.get('texts()'), '0 of 1 character at level 20')

@test
def sending_cheers_and_alone_note():
    c = client(BO); c('NS.db.settings.style="models"; openMailbox(); run(2); slotFor("P-bo"):Click(); run(.1)'); eq(c.get('slotFor("P-bo").actor.anim'), 67); eq(c.get('slotFor("P-bo").ring.shown'), True)
    c('run(3); grid(858):Click(); NS.Mail.Fill(); run(2); NS.Mail.Send(); run(.5)'); eq(c.get('slotFor("P-bo").actor.anim'), 68); eq(c.get('slotFor("P-bo").signs.mail.shown'), True)
    c = client(); c('slash("camp"); run(1)'); has(c.get('texts()'), 'Log in to your other characters once')

@test
def broken_models_and_plain_list():
    c = client(BO, setup='BROKENMODELS=true'); c('NS.db.settings.style="models"; slash("camp"); run(1)'); eq(c.get('slotFor("P-bo").face.shown'), True); c('slotFor("P-bo"):Click()'); eq(c.get('NS.UI.guid'), 'P-bo')
    c = client(BO); c('NS.db.settings.style="list"; openMailbox()'); eq(c.get('MODELLOADS'), 0)
    c('for _,f in ipairs(frames) do if f:IsVisible() and rawget(f,"guid")=="P-bo" then f:Click() end end'); eq(c.get('NS.Mail.target'), 'P-bo')
    c = client(BO); c('NS.db.settings.savedGear=true; NS.db.settings.style="models"; NS.db.characters["P-bo"].sex=3; NS.db.characters["P-bo"].gear={[1]="item:935"}; slash("camp"); run(2)'); eq(c.get('slotFor("P-bo").actor.model'), 'unit7'); eq(c.get('slotFor("P-bo").actor.worn'), 1)

@test
def models_line_up_with_click_areas():
    c = client(*[alt('P-%d' % i, 'Alt%s' % chr(65 + i)) for i in range(5)]); c('NS.db.settings.style="models"; slash("camp"); run(1)'); eq(len(c.get('who()').split()), 6)
    for g in c.get('who()').split():
        c('F=slotFor("%s"); A=F.actor; H=RECT(NS.Gathering.host); Q=RECT(F); PX,PY=NS.Gathering.scene:Project3DPointTo2D(A.x,A.y,0); S=RECT(NS.Gathering.scene)' % g)
        q, h, s = c.get('Q'), c.get('H'), c.get('S'); assert h[1] <= q[1] and q[3] <= h[3] and h[2] <= q[2] and q[4] <= h[4], 'outside the scene'
        assert abs((q[1] + q[3]) / 2 - (s[1] + c.get('PX') / 2)) < 2 and abs(q[2] - (s[4] - c.get('PY') / 2)) < 2, 'the click area is not on the model'

@test
def the_scene_lives_on_the_alts_tab():
    c = client(BO, alt('P-h', 'Hugo', race='Orc', extra='c.faction="Horde"')); c('slash(""); run(1); function home() return NS.Gathering.host.parent==NS.Gathering.win and "window" or "alts" end')
    eq(c.get('home()'), 'alts'); has(c.get('who()'), 'P-h'); has(c.get('texts()'), 'Bo Ironwood'); eq(c.get('button("The Gathering")'), None)
    n = c.get('MODELLOADS'); c('openMailbox()'); eq(c.get('home()'), 'window'); lacks(c.get('who()'), 'P-h'); has(c.get('texts()'), '3. Fill')
    c('closeMailbox()'); eq(c.get('home()'), 'alts'); has(c.get('who()'), 'P-h'); has(c.get('who()'), 'P-bo')
    c('NS.db.settings.mailPanel=false; openMailbox(); slotFor("P-bo"):Click(); run(.5)'); eq(c.get('NS.UI.guid'), 'P-bo'); eq(c.get('NS.Mail.target'), None); c('closeMailbox()')
    c('NS.UI.Open("alts"); run(.5); HearthSideWindow:SetWidth(1000); run(.5)'); assert c.get('slotFor("P-bo")')
    c('NS.db.settings.altsScene=false; NS.Changed(); run(.5)'); eq(c.get('who()'), ''); assert c.get('button("The Gathering")')

FOLK = 'function fig(g) return slotFor(g).figure end;'
@test
def little_people_wander_and_stay_in_the_scene():
    c = client(*[alt('P-%d' % i, 'Alt%s' % chr(65 + i), race=r, cls=k) for i, (r, k) in enumerate((('Tauren', 'DRUID'), ('Gnome', 'MAGE'), ('Skyborne', 'PRIEST'), ('Scourge', 'WARLOCK'), ('Naga', 'TINKER')))])
    c(FOLK + 'slash(""); run(.3); X0={}; for g in who():gmatch("%S+") do X0[g]=fig(g).y end'); eq(c.get('MODELLOADS') > 0, True)  # the furniture is still 3D
    eq(len(c.get('who()').split()), 6)
    c("""H=RECT(NS.Gathering.host); MOVED=0; FLIPS=0
    for t=1,1200 do step(1/20); for g in who():gmatch("%S+") do local q=RECT(slotFor(g)); assert(q[1]>=H[1]-2 and q[3]<=H[3]+2 and q[2]>=H[2] and q[4]<=H[4], "wandered off: "..g) end end
    for g,y in pairs(X0) do if math.abs(fig(g).y-y)>.2 then MOVED=MOVED+1 end end""")
    assert c.get('MOVED') >= 4, c.get('MOVED')
    c('P=slotFor("P-1"); P.scripts.OnEnter(P); local y=P.figure.y; run(5); assert(P.figure.y==y, "it ran away from the mouse"); P.scripts.OnLeave(P)')
    c('NS.db.settings.animate=false; NS.Changed(); run(.3); local y=fig("P-0").y; run(20); assert(fig("P-0").y==y)')
    c('n=#frames; for i=1,40 do NS.Changed(); run(.1) end'); eq(c.get('#frames'), c.get('n'))

@test
def little_people_sleep_wave_and_take_mail():
    c = client(alt('P-r', 'Rest', extra='c.rested.percent=100'), BO); c(FOLK + 'openMailbox(); run(1)')
    eq(c.get('fig("P-r").showing'), 'eyesShut'); eq(c.get('fig("P-r").z[1].shown'), True)
    c('slotFor("P-r"):Click(); run(.3)'); eq(c.get('fig("P-r").showing'), 'eyesHappy'); eq(c.get('fig("P-r").ring.shown'), True); eq(c.get('fig("P-r").z[1].shown'), False)
    c('slotFor("P-bo"):Click(); grid(858):Click(); NS.Mail.Fill(); run(2); NS.Mail.Send(); run(.5)'); eq(c.get('fig("P-bo").joy > 1'), True); eq(c.get('slotFor("P-bo").signs.mail.shown'), True)

@test
def everyone_has_room():
    for n in range(0, 6):
        c = client(*[alt('P-%d' % i, 'Alt%s' % chr(65 + i), race='Human', cls='MAGE') for i in range(n)]); c(FOLK + 'slash(""); run(.3)')
        c('S={}; for g in who():gmatch("%S+") do S[#S+1]=fig(g).y end; table.sort(S); for i=2,#S do assert(S[i]-S[i-1]>1.05, "too close: "..S[i]-S[i-1]) end'); eq(c.get('#S'), n + 1)
    c("""CLOSE,ALL=0,0; for t=1,1200 do step(1/20); if t%10==0 then local ys={}; for g in who():gmatch("%S+") do ys[#ys+1]=fig(g).y end; table.sort(ys); for i=2,#ys do ALL=ALL+1; if ys[i]-ys[i-1]<.6 then CLOSE=CLOSE+1 end end end end""")
    assert c.get('CLOSE / ALL') < .15, c.get('CLOSE / ALL')
    c('openMailbox(); run(.3); S={}; for g in who():gmatch("%S+") do S[#S+1]=fig(g).y end; table.sort(S); for i=2,#S do assert(S[i]-S[i-1]>.8, "too close at the mailbox") end')
    c("""CLOSE,ALL=0,0; for t=1,1200 do step(1/20); if t%10==0 then local ys={}; for g in who():gmatch("%S+") do ys[#ys+1]=fig(g).y end; table.sort(ys); for i=2,#ys do ALL=ALL+1; if ys[i]-ys[i-1]<.6 then CLOSE=CLOSE+1 end end end end""")
    assert c.get('CLOSE / ALL') < .1, c.get('CLOSE / ALL')
    c('closeMailbox(); NS.db.settings.style="models"; NS.UI.Open("alts"); NS.Changed(); run(.5)'); eq(c.get('slotFor("P-0").actor ~= nil'), True)

@test
def painted_characters():
    c = client(alt('P-m', 'Pip', cls='MAGE'), alt('P-w', 'Bim', cls='WARLOCK', extra='c.rested.percent=100'), alt('P-f', 'Fay', cls='MAGE', extra='c.sex=3'), BO); c(FOLK + 'NS.FigureSheets.Gnome3=nil; NS.FigureSheets.Orc2=nil; NS.FigureSheets.Skyborne2=nil; slash(""); run(.5)')  # as if these had no sheet
    for g in ('P-m', 'P-w'):
        eq(c.get('fig("%s").whole.shown' % g), True); has(c.get('fig("%s").whole.texture' % g), 'GnomeMale'); eq(c.get('fig("%s").hat.shown' % g), False); eq(c.get('fig("%s").eyes.shown' % g), False)
    eq(c.get('fig("P-f").whole.shown'), False); eq(c.get('fig("P-f").hat.shown'), True)
    eq(c.get('math.floor(3*math.min(fig("P-m").whole.coord[1],fig("P-m").whole.coord[2])+.02)'), 1); eq(c.get('math.floor(3*fig("P-w").whole.coord[3]+.02)'), 2)  # the mage and the warlock's squares
    c('L,R=0,0; for i=1,1200 do step(1/20); local f=fig("P-m"); if f.whole.coord[1]>f.whole.coord[2] then L=L+1 else R=R+1 end; assert((f.whole.coord[1]>f.whole.coord[2])==f.flip) end')
    assert c.get('L') > 0 and c.get('R') > 0
    c('n=#frames; NS.db.characters["P-m"].race="Skyborne"; NS.Changed(); run(.5)'); eq(c.get('fig("P-m").whole.shown'), False); eq(c.get('fig("P-m").hat.shown'), True)

@test
def the_gear_page_uses_the_artwork():
    c = client(alt('P-m', 'Pip', cls='MAGE', extra='c.gear={[16]="item:935"}'), BO)
    c('slash(""); run(.5); LOADS=MODELLOADS; NS.UI.Open("gear","P-m"); run(1); function big() for _,f in ipairs(frames) do local g=rawget(f,"figure"); if g and g.still and f:IsVisible() then return f end end end')
    has(c.get('big().figure.whole.texture'), 'GnomeMaleBig'); eq(c.get('big().figure.class'), 'MAGE')
    c('local a,b=RECT(big()),RECT(big().parent); assert(a[1]>=b[1]+50 and a[3]<=b[3]-50 and a[2]>=b[2]+50 and a[4]<=b[4]); big():Click(); run(.2)'); eq(c.get('big().figure.showing'), 'eyesHappy')
    c('function off() local n=0; NS.Changed(); run(.3); for _,f in ipairs(frames) do if rawget(f,"gap") and f:IsVisible() and f.gap.shown then n=n+1 end end return n end; NS.UI.Open("gear","P-m"); GAPS=off()')
    c('local old=C_Item.GetItemInfoInstant; C_Item.GetItemInfoInstant=function(i) local a,b,d,_,e=old(i); return a,b,d,"INVTYPE_2HWEAPON",e end'); eq(c.get('off()'), c.get('GAPS') - 1)
    c('NS.UI.Open("gear","P-bo"); run(.5)'); assert c.get('big()')
    c('NS.db.settings.style="models"; NS.Changed(); run(.5)'); eq(c.get('big()'), None)

@test
def item_level_waits_for_the_game():
    c = client(); lv = c.get('NS.me.itemLevel'); assert lv > 0
    c('ILVL=0; fire("PLAYER_EQUIPMENT_CHANGED",1); run(1)'); eq(c.get('NS.me.itemLevel'), lv)  # not ready: keep the old one
    c('ILVL=28; run(3)'); eq(c.get('NS.me.itemLevel'), 28)  # asked again by itself
    c('ILVL=0; fire("PLAYER_EQUIPMENT_CHANGED",1); run(30); n=0; local old=GetAverageItemLevel; GetAverageItemLevel=function() n=n+1; return old() end; run(30)'); eq(c.get('n'), 0)  # and doesn't ask forever
    c(BO); c('NS.db.characters["P-bo"].itemLevel=0'); c.reload(); eq(c.get('NS.db.characters["P-bo"].itemLevel'), None); c('slash(""); run(.5)')

@test
def full_names_when_first_names_match():
    c = client(alt('P-1', 'Kota', 'Arkbinky'), alt('P-2', 'Kota', 'Wildheart')); c('NS.db.recipes[7418]=NS.db.recipes[7418] or {name="Enchant Bracer",reagents={},made=0}; NS.Crafts.Add("P-1",7418,1); NS.Crafts.Add("P-2",7418,1); NS.UI.Open("tocraft"); run(.5)')
    t = c.get('texts()'); has(t, 'Kota Arkbinky'); has(t, 'Kota Wildheart')

@test
def three_looks():
    c = client(BO); c('slash(""); run(.5)'); assert c.get('slotFor("P-bo").figure')
    c('NS.db.settings.style="models"; NS.Changed(); run(1)'); assert c.get('slotFor("P-bo").actor'); eq(len(c.get('who()').split()), 2)
    c('NS.db.settings.style="list"; NS.Changed(); run(1)'); eq(c.get('who()'), ''); has(c.get('texts()'), 'Bo Ironwood')
    c('NS.db.settings.style="figures"; NS.Changed(); run(1)'); assert c.get('slotFor("P-bo").figure'); eq(len(c.get('who()').split()), 2)
    c('NS.db.settings.style=nil; NS.db.settings.scene=false'); c.reload(); eq(c.get('NS.db.settings.style'), 'list')

@test
def the_camera_model_matches_the_game():
    # Measured in a screenshot at 1.2 pixels per unit: a character at y 1.15 stood 194 pixels right of centre.
    c = client(); c('slash("camp"); run(1); M=NS.Gathering.scene; M.fov=.5; M.eye={7.2,0,1.15}; X=M:Project3DPointTo2D(-.75,1.15,0)/2-M:GetWidth()/2')
    assert abs(c.get('X') * 1.2 - 194) < 8, c.get('X') * 1.2

@test
def the_scene_does_not_reload_models():
    c = client(BO); c('NS.db.settings.style="models"; slash("camp"); run(2)'); n = c.get('MODELLOADS'); c('for i=1,20 do NS.Changed(); run(.2) end'); eq(c.get('MODELLOADS'), n)
    c('GEAR[1]=1482; fire("PLAYER_EQUIPMENT_CHANGED",1); run(1)'); eq(c.get('MODELLOADS'), n + 1)  # but new gear shows on you

@test
def shares_the_mailbox_with_guildhold():
    c = client(BO); c('CreateFrame("Frame","GuildBankToonsMailHelper",MailFrame); openMailbox()'); eq(c.get('NS.Gathering.IsOpen()'), False)
    c('HearthSideMailTab:Click(); run(.3)'); eq([c.get('NS.Gathering.IsOpen()'), c.get('GuildBankToonsMailHelper.shown')], [True, False])
    c('HearthSideMailTab:Click(); run(.3)'); eq([c.get('NS.Gathering.IsOpen()'), c.get('GuildBankToonsMailHelper.shown')], [False, True])

# Crafting -------------------------------------------------------------------------------------------------------------------------------
SEW = 'TRADE={skill=197,recipes={[2963]=true,[2389]=true,[3915]=true}}; fire("TRADE_SKILL_SHOW"); run(1);'
MAIN = 'ME={guid="P-main",first="Max",last="Ironwood",class="WARRIOR",race="Human",level=60,professions={}}; BAGS={[0]={size=16,{id=2589,n=5}}}'
def groups(c): return {g: {m.id: (m.have, m.need, m.missing, m.make) for m in c.get('NS.Crafts.Sorted()')[g].values()} for g in ('farm', 'buy', 'make', 'ready')}

@test
def farm_on_the_main_for_the_alt():
    c = client(); c(SEW); eq(c.get('NS.db.recipes[2389].reagents[2996]'), 3); eq(c.get('NS.db.recipes[2389].reagents[2770]'), None)
    c('NS.UI.Open("crafts",NS.guid); run(.5)'); t = c.get('texts()'); has(t, 'Red Linen Robe'); has(t, 'Missing materials'); has(t, 'Open Enchanting once')
    c('for _,f in ipairs(frames) do if f:IsVisible() and rawget(f,"id")==2389 and rawget(f,"add") then f.add:Click(); f.add:Click(); f.add:Click(); f.add:Click(); f.add:Click(); f.add:Click(); f.add:Click(); F=f end end; run(.5)')
    has(c.get('texts()'), 'On list: 7'); has(c.get('enter(F)'), 'Bolt of Linen Cloth = 0 / 3')
    c.reload(MAIN); c(CAST); g = groups(c)  # 7 robes = 21 bolts = 42 cloth; Anna has 32 and Max 5
    eq(g['farm'], {2589: (37, 42, 5, 0)}); eq(g['make'], {2996: (0, 21, 0, 21)}); eq(sorted(g['buy']), [2320, 2604])
    has(tip(c, 2589), 'To craft: Red Linen Robe = 37 / 42'); lacks(tip(c, 858), 'To craft')
    c('slash("craft"); run(.5)'); t = c.get('texts()'); has(t, '37 / 42'); has(t, 'Anna Ironwood|r: |cffffd100Needs materials'); has(t, 'Buy from a vendor')
    c('NS.db.settings.farmList=true; NS.Changed(); run(.5)'); eq(c.get('HearthSideFarmList.shown'), True)
    c('BAGS[0][1].n=10; fire("BAG_UPDATE_DELAYED"); run(1)'); eq(c.get('HearthSideFarmList.shown'), False); has(tip(c, 2589), 'enough')
    c('BAGS[0][2]={id=2320,n=20}; BAGS[0][3]={id=2604,n=20}; fire("BAG_UPDATE_DELAYED"); run(1)'); has(c.get('texts()'), 'Make parts first')
    c('NS.db.settings.breakDown=false; NS.Changed(); run(.5)'); eq(groups(c)['farm'], {2996: (0, 21, 21, 0)})

def picked(c): return sorted((s.id, s.n) for s in c.get('NS.Mail.selected').values())
@test
def mailbox_button_selects_crafts():
    anna = 'Player-1-01'
    c = client(setup='BAGS[0]={size=16,{id=2589,n=4}}; BAGS[1]={size=0}'); c(SEW + 'NS.Crafts.Add(NS.guid,2389,3)')  # 9 bolts = 18 cloth, 6 thread, 6 dye
    c.reload(MAIN.replace('{id=2589,n=5}', '{id=2589,n=20},{id=2589,n=8},{id=2320,n=20},{id=858,n=2}')); c(CAST)
    c('openMailbox(); button("To Craft items"):Click()'); has(c.get('NS.Mail.status'), 'Click a character first')
    has(c.get('enter(slotFor("%s"))' % anna), 'carrying materials')
    c('slotFor("%s"):Click(); grid(858):Click(); for i=1,2 do button("To Craft items"):Click() end' % anna)
    eq(picked(c), [(858, 2), (2320, 6), (2589, 6), (2589, 8)])  # she has 4 of 18: a whole stack of 8, and 6 split off
    c('button("3. Fill"):Click(); run(4); button("4. Send"):Click(); run(2)'); eq(c.get('#SENTMAIL[1].items'), 4)
    c('run(1); button("To Craft items"):Click()'); eq(picked(c), []); has(c.get('NS.Mail.status'), "Nothing in your bags is needed for Anna Ironwood's crafts")
    lacks(c.get('enter(slotFor("%s"))' % anna), 'carrying materials')

@test
def crafts_mail_goes_to_the_right_maker():
    c = client(alt('P-sew', 'Sue', extra='c.professions={[197]={name="Tailoring",rank=200,max=225,primary=true,scanned=1,recipes={[2389]="Robe"}}}; c.bags.items={}'),
               alt('P-bolt', 'Bob', extra='c.professions={[197]={name="Tailoring",rank=50,max=75,primary=true,scanned=1,recipes={[2963]="Bolt"}}}; c.bags.items={}'),
               setup='ME.professions={}; BAGS[0]={size=16,{id=2589,n=20},{id=2996,n=1}}; BAGS[1]={size=0}; BAGS[6]={size=4,{id=2604,n=9}}')
    c('BANKOPEN=true; fire("BANKFRAME_OPENED"); run(1); fire("BANKFRAME_CLOSED"); BANKOPEN=false; for _,id in ipairs({2389,2963}) do NS.Crafts.Learn(id,197) end; NS.Crafts.Add("P-sew",2389,2); openMailbox(); NS.Mail.SetTarget("P-sew"); NS.Mail.SelectCrafts()')
    eq(picked(c), [(2996, 1)]); has(c.get('NS.Mail.status'), 'Your bank has more')  # six bolts needed: one is here, Bob makes five
    c('NS.Mail.selected={}; NS.Mail.SetTarget("P-bolt"); NS.Mail.SelectCrafts()'); eq(picked(c), [(2589, 10)])
    c('NS.me.professions={[197]={name="Tailoring",rank=1,max=75,primary=true,scanned=1,recipes={[3915]="Shirt"}}}; NS.Crafts.Learn(3915,197); NS.Crafts.Add(NS.guid,3915,1); NS.Mail.selected={}; NS.Mail.SetTarget("P-sew"); NS.Mail.SelectCrafts()')
    eq(picked(c), [])  # that bolt is for my own shirt

@test
def materials_are_not_counted_twice():
    c = client(); c(SEW + 'BAGS[0]={size=16,{id=2996,n=4},{id=2320,n=20},{id=2604,n=20}}; BAGS[1]={size=0}; fire("BAG_UPDATE_DELAYED"); run(1); NS.Crafts.Add(NS.guid,2389,1); NS.Crafts.Add(NS.guid,3915,2)')
    s = c.get('(function() local _,s=NS.Crafts.Plan(); return s[NS.db.craft[1]].." "..s[NS.db.craft[2]] end)()'); eq(s, 'ready missing'); eq(groups(c)['farm'], {2589: (0, 2, 2, 0)})
    c.reload(MAIN.replace('2589,n=5', '2996,n=1')); eq(c.get('(function() local _,s=NS.Crafts.Plan(); return s[NS.db.craft[2]] end)()'), 'mail')

@test
def crafting_ticks_it_off():
    c = client(); c(SEW + 'NS.Crafts.Add(NS.guid,3915,2); fire("UNIT_SPELLCAST_SUCCEEDED","party1","x",3915); fire("UNIT_SPELLCAST_SUCCEEDED","player","x",3915)'); eq(c.get('NS.db.craft[1].n'), 1)
    c('fire("UNIT_SPELLCAST_SUCCEEDED","player","x",3915)'); eq(c.get('#NS.db.craft'), 0); has(c.get('PRINTED[#PRINTED]'), 'Brown Linen Shirt is done')
    c('NS.Crafts.Add(NS.guid,3915,1); run(.5); slash("craft"); run(.5); button("-"):Click(); run(.5)'); eq(c.get('#NS.db.craft'), 0); has(c.get('texts()'), 'Nothing yet')

@test
def crafts_edge_cases():
    c = client(alt('P-al', 'Al', extra='c.professions={[171]={name="Alchemy",rank=300,max=300,primary=true,scanned=1,recipes={[501]="A",[502]="B"}}}'), alt('P-ho', 'Hob', extra='c.faction="Horde"; c.professions={[197]={name="Tailoring",rank=1,max=75,primary=true,scanned=1,recipes={[2963]="Bolt"}}}'))
    c('for _,id in ipairs({501,502,2963}) do NS.Crafts.Learn(id,171) end; NS.Crafts.Add("P-al",501,1)'); eq(list(groups(c)['farm']), [9001])  # not "transmute it back"
    c('NS.Crafts.Add("P-ho",2963,1)'); eq(c.get('#NS.Crafts.List()'), 1); eq(c.get('(select(2,NS.Crafts.List()))'), 1)
    c('NS.Forget("P-al"); NS.Forget("P-ho")'); eq(c.get('#NS.db.craft'), 0)
    c('TRADE={skill=333,recipes={[7418]=true}}; fire("TRADE_SKILL_SHOW"); run(1); NS.Crafts.Add(NS.guid,7418,2); NS.UI.Open("tocraft"); run(.5); NS.UI.Open("crafts",NS.guid); run(.5)'); has(c.get('texts()'), 'Enchant Bracer')
    c('NS.db.recipes={}; NS.db.craft={}; NS.Changed(); run(.5)'); has(c.get('texts()'), 'Open Enchanting once on this character')

# Notes, warnings, buttons ------------------------------------------------------------------------------------------------------------
@test
def todo_shows_at_login_until_ticked():
    c = client(BO); c('NS.UI.OpenCharacter("P-bo"); run(.5); for _,f in ipairs(frames) do if f.kind=="EditBox" and f:IsVisible() then f:SetText("Buy arrows"); f.scripts.OnEnterPressed(f) end end; run(.5)'); has(c.get('texts()'), 'Buy arrows')
    bo = 'ME={guid="P-bo",first="Bo",last="Ironwood",class="ROGUE",race="Gnome",level=20}'
    c.reload(); c(CAST); eq(c.get('HearthSideNotes'), None)
    c.reload(bo); c(CAST); has(c.get('texts()'), 'Buy arrows'); c('for _,f in ipairs(frames) do if f.kind=="CheckButton" and f:IsVisible() and f.label.text=="Buy arrows" then f:Click() break end end; run(1)')
    eq(c.get('#NS.me.todo'), 0); c.reload(bo); eq(c.get('HearthSideNotes'), None)

# Today ---------------------------------------------------------------------------------------------------------------------------
@test
def cooldowns_are_remembered():
    c = client(BO); c('TRADE={skill=171,recipes={[501]=true,[502]=true}}; ME.professions[1]={"Alchemy",171,200,225}; fire("SKILL_LINES_CHANGED"); run(1); COOLDOWNS={[501]=172800,[502]=172800}; fire("TRADE_SKILL_SHOW"); run(1)')
    eq(c.get('#NS.Track.Cooldowns(NS.me)'), 1); eq(c.get('NS.Track.Cooldowns(NS.me)[1].more'), 1); eq(c.get('NS.Signs(NS.me,NS.guid).ready'), None)
    c('NS.UI.Open("today"); run(.5)'); t = c.get('texts()'); has(t, 'Transmute: A to B and 1 other'); has(t, 'in 2 days')
    c.reload('ME={guid="P-2",first="Zed",last="Ironwood",class="ROGUE",race="Gnome",level=60}; days(3)'); c(CAST)
    c('NS.UI.Open("today"); run(.5)'); has(c.get('texts()'), 'Transmute: A to B and 1 other: ready to craft'); eq(c.get('NS.Signs(NS.db.characters["Player-1-01"],"Player-1-01").ready'), True)
    c('NS.UI.Open("progress","Player-1-01"); run(.5)'); has(c.get('texts()'), 'Ready')

@test
def a_cooldown_used_up_early_or_reset():
    c = client(); c('TRADE={skill=197,recipes={[2963]=true}}; COOLDOWNS={[2963]=90000}; fire("TRADE_SKILL_SHOW"); run(1); COOLDOWNS={}; fire("TRADE_SKILL_LIST_UPDATE"); run(1)'); eq(c.get('NS.Track.Cooldowns(NS.me)[1].ready<=NS.Now()'), True)
    c('NS.me.cooldowns=nil; COOLDOWNS={[2963]=30}; fire("TRADE_SKILL_LIST_UPDATE"); run(1)'); eq(c.get('#NS.Track.Cooldowns(NS.me)'), 0)

@test
def lockouts_and_time_played():
    c = client(setup='SAVED={{"Molten Core",1,86400*3,9,true,false,0,true,40,"40 Player",10,4},{"Old Place",2,0,9,false,false,0,true,40,"40 Player",1,1}}')
    eq(c.get('#NS.me.lockouts'), 1); c('NS.UI.Open("progress",NS.guid); run(.5)'); t = c.get('texts()'); has(t, 'Molten Core'); has(t, '4 of 10 bosses'); has(t, 'resets in 3 days'); has(t, 'Type /played once')
    c('fire("TIME_PLAYED_MSG",86400*2+3600*5,60); run(60); NS.UI.Refresh()'); has(c.get('texts()'), '2 days, 5 hours')
    c.reload('ME={guid="P-2",first="Zed",last="Ironwood",class="ROGUE",race="Gnome",level=60}; SAVED={}; days(4)'); c(CAST); eq(c.get('NS.db.characters["Player-1-01"].played>86400*2+3600*5+50'), True)
    c('NS.UI.Open("today"); run(.5)'); has(c.get('texts()'), 'Molten Core has reset')

@test
def who_needs_you_most():
    c = client(alt('P-m', 'Mia', extra='c.mailbox={letters={NS.Now()+86400*2+5000}}'), alt('P-b', 'Bag', extra='c.freeSlots=0'), alt('P-f', 'Fine'), alt('P-t', 'Todd', extra='c.todo={"a","b","c","d","e","f"}'))
    c('ME.rested=0; fire("UPDATE_EXHAUSTION"); NS.UI.Open("today"); run(.5)'); t = c.get('texts()')
    i = [t.index(n) for n in ('Todd Ironwood', 'Mia Ironwood', 'Bag Ironwood', 'Fine Ironwood')]; eq(i, sorted(i)); has(t, 'and 3 more things'); has(t, 'Doing fine'); has(t, 'Bags are full')

# Items across characters ------------------------------------------------------------------------------------------------------------
@test
def counts_on_every_tooltip():
    c = client(BO, alt('P-m', 'Mia', extra='c.bank={items={[2589]=100}}')); t = tip(c, 2589); has(t, 'Bo Ironwood|r = 7 bags'); has(t, '7 bags, 100 bank'); has(t, 'All characters = 146')
    lacks(tip(c, 1482), 'All characters'); lacks(tip(c, 6948), 'bags')
    c('slash("search linen"); run(1)'); eq(c.get('enter(cell(2589))').count('Bo Ironwood'), 1); c('NS.db.settings.itemCounts=false'); lacks(tip(c, 2589), 'Bo Ironwood')

@test
def who_needs_this():
    prof = 'c.professions={[197]={name="Tailoring",rank=150,max=225,primary=true,scanned=1,recipes={[2963]="Bolt"}}}; NS.db.recipes[2963]={name="Bolt",item=2996,skill=197,makes=1,reagents={[2589]=2}};'
    c = client(alt('P-t', 'Tia', extra=prof), alt('P-p', 'Pam', cls='PRIEST', extra='c.gear={[5]="item:7002"}'), alt('P-w', 'War', cls='WARRIOR', extra='c.gear={[5]="item:7002"}'), alt('P-l', 'Low', cls='MAGE', level=10, extra='c.gear={}'))
    why = lambda i: c.get('(function() local t={}; for _,n in ipairs(NS.Items.WhoNeeds(%d)) do t[#t+1]=NS.db.characters[n.guid].name..": "..n.why end return table.concat(t,"; ") end)()' % i)
    eq(why(2589), 'Tia Ironwood: Tailoring: 1 recipe'); eq(why(7001), 'Pam Ironwood: item level 25, wearing 9'); eq(why(858), '')
    c('openMailbox(); enter(grid(2589))'); eq(c.get('NS.Gathering.wanted["P-t"]'), 'Tailoring: 1 recipe'); c('local g=grid(2589); g.scripts.OnLeave(g)'); eq(c.get('NS.Gathering.wanted'), None)
    c('grid(2589):Click("RightButton"); for t,f in pairs(MENU) do f() end; run(.3)'); eq(c.get('NS.Mail.target'), 'P-t'); eq(c.get('(NS.Mail.Letters())[1][1].n'), 20)

@test
def clean_sweep():
    c = client(BO, alt('P-m', 'Mia', extra='c.bags.items={[2589]=90,[858]=3}')); eq(c.get('#NS.Items.Scattered()'), 1); eq(c.get('NS.Items.Scattered()[1].to'), 'P-m'); eq(c.get('NS.Items.Scattered()[1].total'), 129)
    c('NS.UI.Open("inventory"); run(.5); button("Clean sweep"):Click(); run(.5)'); has(c.get('texts()'), 'Collect on |cfffff468Mia Ironwood'); c('button("Back"):Click(); run(.3)'); eq(c.get('NS.UI.view'), 'inventory'); c('HearthSideWindow:Hide()')
    c('openMailbox(); NS.Mail.SetTarget("P-bo"); run(.2)'); c('NS.Mail.SetTarget("P-m"); run(.2); button("Clean sweep"):Click()'); eq(c.get('select(2,NS.Mail.Letters())'), 2)
    c('NS.Mail.Fill(); run(2); NS.Mail.Send(); run(1)'); eq(c.get('#SENTMAIL[1].items'), 2); eq(c.get('SENTMAIL[1].to'), 'Mia Ironwood')

# Mail rules -------------------------------------------------------------------------------------------------------------------------------
@test
def mail_rules_go_round_everyone():
    c = client(BO, alt('P-t', 'Tia', extra='c.bags.items={}'), alt('P-p', 'Pam', cls='PRIEST', extra='c.bags.items={[858]=1}'))
    c('NS.UI.Open("inventory"); run(.5); cell(858):Click("RightButton"); MENU["Keep stocked on Pam Ironwood"](); run(.3)'); eq(c.get('NS.Rules.Keep("P-p",858)'), 20); eq(c.get('NS.UI.view'), 'rules')
    c('for i=1,3 do button("-"):Click() end; SHIFT=true; button("-"):Click(); SHIFT=false; run(.3)'); eq(c.get('NS.Rules.Keep("P-p",858)'), 4); has(c.get('texts()'), 'has 1')
    c('NS.Rules.SetKind(5,"P-t"); NS.UI.Open("inventory"); run(.3); cell(2770):Click("RightButton"); MENU["Always mail to Bo Ironwood"](); NS.UI.Open("rules"); run(.3)'); has(c.get('texts()'), 'Copper Ore'); has(c.get('texts()'), 'to |cfffff468Bo Ironwood')
    c('HearthSideWindow:Hide(); openMailbox()')
    for _ in range(3): c('button("Mail rules"):Click(); run(.2); button("3. Fill"):Click(); run(3); button("4. Send"):Click(); run(2)')
    sent = c.get('(function() local t={}; for _,m in ipairs(SENTMAIL) do local n=0; for _,i in ipairs(m.items) do n=n+i[2] end; t[#t+1]=m.to:match("%S+")..n end; table.sort(t); return table.concat(t," ") end)()'); eq(sent, 'Bo10 Pam3 Tia32')
    c('button("Mail rules"):Click()'); has(c.get('NS.Mail.status'), 'nothing to send')

@test
def rules_leave_what_you_need():
    c = client(BO); c('NS.Rules.SetKind(5,"P-bo"); NS.Rules.SetKeep(NS.guid,2589,25)'); eq(c.get('NS.Rules.Plan()["P-bo"][2589]'), 7)
    c('NS.Rules.SetItem(2589,NS.guid)'); eq(c.get('NS.Rules.Plan()["P-bo"]'), None)
    c('NS.Rules.SetItem(2589,nil); NS.Rules.SetKeep("P-bo",2589,10); NS.Rules.SetKeep(NS.guid,2589,0)'); eq(c.get('NS.Rules.Plan()["P-bo"][2589]'), 32)
    c('NS.UI.Open("today"); run(.3)'); has(c.get('texts()'), 'Low on Linen Cloth: 7 of 10, Anna has 32')
    c('NS.Forget("P-bo"); run(.3)'); eq(c.get('NS.Rules.Kind(5)'), None); eq(c.get('NS.db.stock["P-bo"]'), None)

@test
def rules_stay_inside_a_faction():
    c = client(alt('P-h', 'Hog', race='Orc', extra='c.faction="Horde"')); c('NS.db.stock["P-h"]={[2589]=50}; NS.Rules.SetKind(5,"P-h")'); eq(c.get('next((NS.Rules.Plan()))'), None)

# The long game ----------------------------------------------------------------------------------------------------------------------------
@test
def reputations_keys_and_auctions():
    c = client(setup='FACTIONS={{0,"Alliance",4,0,0,0,true},{72,"Stormwind",6,9000,21000,12000},{21,"Booty Bay",4,0,3000,50}}; QUESTS={[7848]=true}; BAGS[1]={size=6,{id=7146}}; ME.level=60; ITEMS[7146]={"The Scarlet Key",1,"INV_Misc_Key_01",13}')
    c('AUCTIONS={{2589,20,7200},{858,5,90000},{2770,1,nil,1}}; fire("OWNED_AUCTIONS_UPDATED"); run(1); NS.UI.Open("progress",NS.guid); run(.5)'); t = c.get('texts()')
    has(t, 'Honored|cff808080  3000 / 12000'); assert t.index('Stormwind') < t.index('Booty Bay'); lacks(t, 'Alliance'); has(t, 'Molten Core\n|cff40ff40Done'); has(t, 'The Scarlet Key\n|cff40ff40Done'); has(t, 'Blackwing Lair\n|cff808080Not yet'); has(t, 'Linen Cloth x20\nends in 2 hours')
    c('FACTIONS={{21,"Booty Bay",5,3000,9000,3100}}; fire("UPDATE_FACTION"); run(3)'); eq(c.get('#NS.Record.Reps(NS.me)'), 2); eq(c.get('NS.me.reps[21].reaction'), 5)
    c.reload('ME={guid="P-2",first="Zed",last="Ironwood",class="ROGUE",race="Gnome",level=10}; CLOCK=CLOCK+10000'); c(CAST); c('NS.UI.Open("today"); run(.5)'); t = c.get('texts()'); has(t, '1 auction has ended'); has(t, 'Auction ends')
    c.reload('CLOCK=CLOCK+100'); c('fire("MAIL_INBOX_UPDATE"); run(1)'); eq(c.get('#NS.me.auctions.list'), 1)

@test
def what_can_we_make():
    c = client(); c(SEW + 'NS.UI.Open("tocraft"); run(.5); button("What can we make?"):Click(); run(.5)'); t = c.get('texts()'); has(t, 'Red Linen Robe'); has(t, 'Tailoring: |cff3fc7ebAnna Ironwood')
    c('for _,f in ipairs(frames) do if f.kind=="EditBox" and f:IsVisible() then f:SetText("robe") end end; run(.5)'); lacks(c.get('texts()'), 'Brown Linen Shirt'); c('button("Add"):Click(); run(.3)'); eq(c.get('NS.Crafts.Planned(NS.guid,2389)'), 1); has(c.get('texts()'), 'On list: 1')

@test
def gold_over_time():
    c = client(BO); c('slash("gold"); run(.5)'); has(c.get('texts()'), 'Come back tomorrow'); c('days(1); MONEY=MONEY+50000; fire("PLAYER_MONEY"); run(3); days(9); NS.UI.Refresh()')
    h = c.get('NS.Record.History(12)'); eq([h[i] for i in range(1, 13)], [False] + [1235567] + [1285567] * 10)
    t = c.get('texts()'); lacks(t, 'Come back tomorrow'); has(t, 'Not known yet'); c('days(400); NS.Record.Gold()'); eq(c.get('(function() local n=0; for _ in pairs(NS.db.gold) do n=n+1 end return n end)()'), 1)

@test
def five_gathering_spots():
    c = client(*[alt('P-%d' % i, 'Alt%s' % chr(65 + i), level=60) for i in range(5)]); c('NS.Gathering.CheckUnlocks()'); eq(c.get('NS.Gathering.Spot().key'), 'festival'); eq(c.get('NS.Gathering.NextSpot()'), None)
    for s in ('harbor', 'festival'): c('NS.db.settings.spot="%s"; slash("camp"); run(1); slash("camp")' % s)

@test
def expiring_mail_warning():
    c = client(alt('P-m', 'Mia', extra='c.mailbox={letters={NS.Now()+86400*2+5000}}')); c.reload(); c(CAST); has(c.get('texts()'), 'expires in 2 days'); has(c.get('table.concat(PRINTED,"")'), 'Mia Ironwood')

@test
def settings_and_minimap():
    c = client(BO); c('HearthSideMinimapButton:Click("LeftButton")'); eq(c.get('HearthSideWindow.shown'), True); c('HearthSideMinimapButton:Click("RightButton")'); eq(c.get('NS.Gathering.IsOpen()'), True)
    c('NS.UI.Open("settings"); run(.5); button("+"):Click(); run(.3)'); eq(round(c.get('HearthSideWindow.scale'), 2), 1.05)
    c('for _,f in ipairs(frames) do if f.kind=="CheckButton" and rawget(f,"label") and f.label.text=="Minimap button" then f:Click() end end'); eq(c.get('HearthSideMinimapButton.shown'), False)
    c('slash("debug"); slash("nonsense")')

@test
def survives_an_unknown_player():
    c = client(setup='ME.guid=nil'); has(c.get('table.concat(PRINTED,"")'), "didn't say who you are"); c('slash(""); slash("camp"); slash("search x"); openMailbox(); closeMailbox(); fire("PLAYER_LOGOUT")')

failed = 0
for t in tests:
    if len(sys.argv) > 1 and sys.argv[1] not in t.__name__: continue
    try: t(); print('ok  ', t.__name__)
    except Exception: failed += 1; print('FAIL', t.__name__); traceback.print_exc(limit=-3)
print('%d failed' % failed if failed else 'all passed'); sys.exit(bool(failed))
