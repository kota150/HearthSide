import os
import lupa.lua51 as lua51
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, '..')
def read(*p): return open(os.path.join(*p), encoding='utf-8').read()
FILES = [l.strip() for l in read(ROOT, 'HearthSide.toc').splitlines() if l.strip().endswith('.lua')]

class Client:
    """One simulated game client with the addon loaded and a character logged in."""
    def __init__(self, setup='', measure=None, login=True):
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        if measure: self.lua.globals().MEASURE = measure
        self.lua.execute(read(HERE, 'mockwow.lua')); self.lua.execute(setup)
        self.load(login)
    def load(self, login=True):
        load = self.lua.eval('function(s,n) NS=NS or {}; local c,e=loadstring(s,"@"..n); if not c then error(e,0) end; c("HearthSide",NS) end')
        for f in FILES: load(read(ROOT, f), f)
        self('fire("ADDON_LOADED","HearthSide")')
        if login: self('fire("PLAYER_LOGIN"); run(4)')
    def reload(self, code=''):
        """/reload, or with code, logging in to another character: only the saved variables survive."""
        self('fire("PLAYER_LOGOUT")')
        self.lua.execute('local saved,clock=HearthSideDB,CLOCK; NS=nil; RESET(); CLOCK=clock; HearthSideDB=saved'); self.lua.execute(code); self.load()
    def __call__(self, code):
        r = self.lua.execute(code); self.check(); return r
    def get(self, expr): return self.lua.eval(expr)
    def check(self):
        n = self.get('#ERRORS')
        if n: raise AssertionError(str(self.get('ERRORS[1]')))
