import unittest,sqlite3,base64,io
from PIL import Image
import avatars
class AvatarTests(unittest.TestCase):
 def setUp(self):
  self.c=sqlite3.connect(':memory:');self.c.executescript('CREATE TABLE profiles(uid TEXT PRIMARY KEY); CREATE TABLE links(sender TEXT,receiver TEXT,accepted INTEGER);');avatars.schema(self.c)
 def image(self):
  b=io.BytesIO();Image.new('RGB',(800,600),'red').save(b,'PNG');return base64.b64encode(b.getvalue()).decode()
 def test_format(self):
  v=avatars.normalize(self.image());im=Image.open(io.BytesIO(base64.b64decode(v)));self.assertEqual((im.format,im.size),('WEBP',(512,512)))
 def test_invalid(self):
  for v in ['!!!!',base64.b64encode(b'not an image').decode(),'a'*4000001]:
   with self.assertRaises(ValueError):avatars.normalize(v)
 def test_privacy_and_removal(self):
  v=avatars.normalize(self.image());avatars.write(self.c,'a',v)
  self.assertEqual(avatars.read(self.c,'a','a')['avatar_base64'],v)
  self.assertIsNone(avatars.read(self.c,'b','a'));self.c.execute("INSERT INTO links VALUES('a','b',0)");self.assertIsNone(avatars.read(self.c,'b','a'))
  self.c.execute('UPDATE links SET accepted=1');self.assertEqual(avatars.read(self.c,'b','a')['avatar_base64'],v)
  avatars.write(self.c,'a',None);self.assertIsNone(avatars.read(self.c,'a','a')['avatar_base64'])
