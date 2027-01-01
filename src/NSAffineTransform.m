/** <title>NSAffineTransform.m</title>

   <abstract>
   This class provides a way to perform affine transforms.  It provides 
   a matrix for transforming from one coordinate system to another.
   </abstract>
   Copyright (C) 1996,1999 Free Software Foundation, Inc.

   Author: Ovidiu Predescu <ovidiu@net-community.com>
   Date: August 1997
   Author: Richard Frith-Macdonald <richard@brainstorm.co.uk>
   Date: March 1999
   
   This file is part of the GNUstep Base Library.

   This library is free software; you can redistribute it and/or
   modify it under the terms of the GNU Lesser General Public
   License as published by the Free Software Foundation; either
   version 2 of the License, or (at your option) any later version.
   
   This library is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
   Library General Public License for more details.

   You should have received a copy of the GNU Lesser General Public
   License along with this library; if not, write to the Free
   Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
   Boston, MA 02111 USA.
*/

#include <string.h>
#import "common.h"
#include <math.h>
#include <libkern/OSByteOrder.h>
#include <objc/runtime.h>

#define	EXPOSE_NSAffineTransform_IVARS	1

#import <Foundation/NSArray.h>
#import <Foundation/NSData.h>
#import <Foundation/NSError.h>
#import <Foundation/NSException.h>
#import <Foundation/FoundationErrors.h>
#import <Foundation/NSAffineTransform.h>
#import <Foundation/NSCoder.h>
#import <Foundation/NSSerialization.h>

#define NSDebugLLog(fmt, ...)

/* Private definitions */
#define A _matrix.m11
#define B _matrix.m12
#define C _matrix.m21
#define D _matrix.m22
#define TX _matrix.tX
#define TY _matrix.tY

/* A Postscript matrix looks like this:

  /  a  b  0 \
  |  c  d  0 |
  \ tx ty  1 /

 */

static const CGFloat pi = 3.1415926535897932384626434;

#if 0
#define valid(o) NSAssert((IS_IDENTITY(o) && o->A==1.0 && o->B==0.0 && o->C==0.0 && o->D==1.0) || (IS_FLIP_Y(o) && o->A==1.0 && o->B==0.0 && o->C==0.0 && o->D==-1.0) || !(IS_IDENTITY(o)||IS_FLIP_Y(o)), NSInternalInconsistencyException) 
#define check() valid(self)
#else
#define valid(o)
#define check()
#endif

/* The two flags cache whether the 2x2 part is the identity or a vertical flip.
 * On the legacy ABI Apple's instance has room for the matrix only (a subclass
 * puts its own instance variables right after it), so there they are computed
 * from the matrix instead of stored. */
#if __OBJC2__
#define IS_IDENTITY(o) ((o)->_isIdentity)
#define IS_FLIP_Y(o) ((o)->_isFlipY)
#define SET_IDENTITY(o, v) ((o)->_isIdentity = (v))
#define SET_FLIP_Y(o, v) ((o)->_isFlipY = (v))
#else
static inline BOOL _isUnitScale(NSAffineTransformStruct m, CGFloat d)
{
  return m.m11 == 1.0 && m.m12 == 0.0 && m.m21 == 0.0 && m.m22 == d;
}
#define IS_IDENTITY(o) _isUnitScale((o)->_matrix, 1.0)
#define IS_FLIP_Y(o) _isUnitScale((o)->_matrix, -1.0)
#define SET_IDENTITY(o, v) ((void) 0)
#define SET_FLIP_Y(o, v) ((void) 0)
#endif

/* Quick function to multiply two coordinate matrices. C = AB */
static inline NSAffineTransformStruct 
matrix_multiply (NSAffineTransformStruct MA, NSAffineTransformStruct MB)
{
  NSAffineTransformStruct MC;
  MC.m11 = MA.m11 * MB.m11 + MA.m12 * MB.m21;
  MC.m12 = MA.m11 * MB.m12 + MA.m12 * MB.m22;
  MC.m21 = MA.m21 * MB.m11 + MA.m22 * MB.m21;
  MC.m22 = MA.m21 * MB.m12 + MA.m22 * MB.m22;
  MC.tX  = MA.tX * MB.m11 + MA.tY * MB.m21 + MB.tX;
  MC.tY  = MA.tX * MB.m12 + MA.tY * MB.m22 + MB.tY;
  return MC;
}

/*
  MC.m11 = MA->A * MB->A + MA->B * MB->C;
  MC.m12 = MA->A * MB->B + MA->B * MB->D;
  MC.m21 = MA->C * MB->A + MA->D * MB->C;
  MC.m22 = MA->C * MB->B + MA->D * MB->D;
  MC.tX  = MA->TX * MB->A + MA->TY * MB->C + MB->TX;
  MC.tY  = MA->TX * MB->B + MA->TY * MB->D + MB->TY;
 */

@implementation NSAffineTransform

static NSAffineTransformStruct identityTransform = {
   1.0, 0.0, 0.0, 1.0, 0.0, 0.0
};

+ (void) initialize
{
  if (self == [NSAffineTransform class])
    {
      // The version macOS records for this class in sequential archives.
      [self setVersion: 1];
    }
}

/**
 * Return an autoreleased instance of this class.
 */
+ (NSAffineTransform*) transform
{
  return AUTORELEASE([[self alloc] init]);
}

/**
 * Appends the transform matrix to the receiver.  This is done by performing a
 * matrix multiplication of the receiver with aTransform so that aTransform
 * is the first transform applied to the user coordinate. The new
 * matrix then replaces the receiver's matrix.
 */
- (void) appendTransform: (NSAffineTransform*)aTransform
{
  if (aTransform == nil)
    {
      /* nil counts as the zero matrix: macOS leaves all zeros here. */
      NSAffineTransformStruct zero = { 0 };
      [self setTransformStruct: matrix_multiply([self transformStruct], zero)];
      return;
    }
  if (object_getClass(self) != [NSAffineTransform class]
      || object_getClass(aTransform) != [NSAffineTransform class])
    {
      [self setTransformStruct: matrix_multiply([self transformStruct],
                                                [aTransform transformStruct])];
      return;
    }

  valid(aTransform);

  if (IS_IDENTITY(aTransform))
    {
      TX += aTransform->TX;
      TY += aTransform->TY;
      check();
      return;
    }

  if (IS_FLIP_Y(aTransform))
    {
      B = -B;
      D = -D;
      TX = aTransform->TX + TX;
      TY = aTransform->TY - TY;
      if (IS_IDENTITY(self))
        {
	  SET_FLIP_Y(self, YES);
	  SET_IDENTITY(self, NO);
	}
      else if (IS_FLIP_Y(self))
        {
	  SET_FLIP_Y(self, NO);
	  SET_IDENTITY(self, YES);
	}
      check();
      return;
    }

  if (IS_IDENTITY(self))
    {
      CGFloat newTX;

      A = aTransform->A;
      B = aTransform->B;
      C = aTransform->C;
      D = aTransform->D;
      newTX = TX * aTransform->A + TY * aTransform->C + aTransform->TX;
      TY = TX * aTransform->B + TY * aTransform->D + aTransform->TY;
      TX = newTX;
      SET_IDENTITY(self, NO);  // because aTransform is not an identity transform.
      SET_FLIP_Y(self, IS_FLIP_Y(aTransform));
      check();
      return;
    }

  if (IS_FLIP_Y(self))
    {
      CGFloat newTX;

      A = aTransform->A;
      B = aTransform->B;
      C = -aTransform->C;
      D = -aTransform->D;
      newTX  = TX * aTransform->A + TY * aTransform->C + aTransform->TX;
      TY  = TX * aTransform->B + TY * aTransform->D + aTransform->TY;
      TX = newTX;
      SET_IDENTITY(self, NO);
      SET_FLIP_Y(self, NO);
      check();
      return;
    }

  _matrix = matrix_multiply(_matrix, aTransform->_matrix);
  SET_IDENTITY(self, NO);
  SET_FLIP_Y(self, NO);
  check();
}

- (NSString*) description
{
  NSAffineTransformStruct m = [self transformStruct];

  return [NSString stringWithFormat:
    @"NSAffineTransform ((%f, %f) (%f, %f) (%f, %f))",
    m.m11, m.m12, m.m21, m.m22, m.tX, m.tY];
}

/**
 * Initialize the transformation matrix instance to the identity matrix.
 * The identity matrix transforms a point to itself.
 */ 
- (id) init
{
  self = [super init];
  if (self != nil)
    {
      _matrix = identityTransform;
      SET_IDENTITY(self, YES);
      SET_FLIP_Y(self, NO);
    }
  return self;
}

/**
 * Initialize the receiever's instance with the instance represented 
 * by aTransform. 
 */
- (id) initWithTransform: (NSAffineTransform*)aTransform
{
  /* Not [self init]: a subclass -init that calls this method would recurse. */
  self = [super init];
  if (self != nil)
    {
      _matrix = identityTransform;
      SET_IDENTITY(self, YES);
      SET_FLIP_Y(self, NO);
      NSAffineTransformStruct m = { 0 };
      if (aTransform != nil)
        {
          m = [aTransform transformStruct];
        }
      [self setTransformStruct: m];
    }
  return self;
}

/**
 * Calculates the inverse of the receiver's matrix and replaces the 
 * receiever's matrix with it.
 */
- (void) invert
{
  CGFloat newA, newB, newC, newD, newTX, newTY;
  CGFloat det;

  if (IS_IDENTITY(self))
    {
      TX = -TX;
      TY = -TY;
      return;
    }

  if (IS_FLIP_Y(self))
    {
      TX = -TX;
      return;
    }

  det = A * D - B * C;
  if (det == 0)
    {
      NSLog (@"error: determinant of matrix is 0!");
      return;
    }

  newA = D / det;
  newB = -B / det;
  newC = -C / det;
  newD = A / det;
  newTX = (-D * TX + C * TY) / det;
  newTY = (B * TX - A * TY) / det;

  NSDebugLLog(@"NSAffineTransform",
	@"inverse of matrix ((%f, %f) (%f, %f) (%f, %f))\n"
	@"is ((%f, %f) (%f, %f) (%f, %f))",
	A, B, C, D, TX, TY,
	newA, newB, newC, newD, newTX, newTY);

  A = newA; B = newB;
  C = newC; D = newD;
  TX = newTX; TY = newTY;
}

/**
 * Prepends the transform matrix to the receiver.  This is done by performing a
 * matrix multiplication of the receiver with aTransform so that aTransform
 * is the last transform applied to the user coordinate. The new
 * matrix then replaces the receiver's matrix.
 */
- (void) prependTransform: (NSAffineTransform*)aTransform
{
  if (aTransform == nil)
    {
      /* nil counts as the zero matrix. Inferred: macOS changes the receiver but does not zero it. */
      NSAffineTransformStruct zero = { 0 };
      [self setTransformStruct: matrix_multiply(zero, [self transformStruct])];
      return;
    }
  if (object_getClass(self) != [NSAffineTransform class]
      || object_getClass(aTransform) != [NSAffineTransform class])
    {
      [self setTransformStruct: matrix_multiply([aTransform transformStruct],
                                                [self transformStruct])];
      return;
    }

  valid(aTransform);

  if (IS_IDENTITY(aTransform))
    {
      CGFloat newTX;

      newTX = aTransform->TX * A + aTransform->TY * C + TX;
      TY = aTransform->TX * B + aTransform->TY * D + TY;
      TX = newTX;
      check();
      return;
    }

  if (IS_FLIP_Y(aTransform))
    {
      CGFloat newTX;

      newTX = aTransform->TX * A + aTransform->TY * C + TX;
      TY = aTransform->TX * B + aTransform->TY * D + TY;
      TX = newTX;
      C = -C;
      D = -D;
      if (IS_IDENTITY(self))
        {
	  SET_FLIP_Y(self, YES);
	  SET_IDENTITY(self, NO);
	}
      else if (IS_FLIP_Y(self))
        {
	  SET_FLIP_Y(self, NO);
	  SET_IDENTITY(self, YES);
	}
      check();
      return;
    }

  if (IS_IDENTITY(self))
    {
      A = aTransform->A;
      B = aTransform->B;
      C = aTransform->C;
      D = aTransform->D;
      TX += aTransform->TX;
      TY += aTransform->TY;
      SET_IDENTITY(self, NO);
      SET_FLIP_Y(self, IS_FLIP_Y(aTransform));
      check();
      return;
    }

  if (IS_FLIP_Y(self))
    {
      A = aTransform->A;
      B = -aTransform->B;
      C = aTransform->C;
      D = -aTransform->D;
      TX += aTransform->TX;
      TY -= aTransform->TY;
      SET_IDENTITY(self, NO);
      SET_FLIP_Y(self, NO);
      check();
      return;
    }

  _matrix = matrix_multiply(aTransform->_matrix, _matrix);
  SET_IDENTITY(self, NO);
  SET_FLIP_Y(self, NO);
  check();
}

/**
 * Applies the rotation specified by angle in degrees.   Points transformed
 * with the transformation matrix of the receiver are rotated counter-clockwise 
 * by the number of degrees specified by angle.
 */
- (void) rotateByDegrees: (CGFloat)angle
{
  [self rotateByRadians: pi * angle / 180];
}

/**
 * Applies the rotation specified by angle in radians.   Points transformed
 * with the transformation matrix of the receiver are rotated counter-clockwise 
 * by the number of radians specified by angle.
 */
- (void) rotateByRadians: (CGFloat)angleRad
{
  if (angleRad != 0.0)
    {
      CGFloat sine;
      CGFloat cosine;
      NSAffineTransformStruct rotm;

      sine = sin (angleRad);
      cosine = cos (angleRad);
      rotm.m11 = cosine;
      rotm.m12 = sine;
      rotm.m21 = -sine;
      rotm.m22 = cosine;
      rotm.tX = rotm.tY = 0;
      _matrix = matrix_multiply(rotm, _matrix);
      SET_IDENTITY(self, NO);
      SET_FLIP_Y(self, NO);
      check();
    }
}

/**
 * Scales the transformation matrix of the reciever by the factor specified
 * by scale.  
 */
- (void) scaleBy: (CGFloat)scale
{
  NSAffineTransformStruct scam = identityTransform;

  scam.m11 = scale;
  scam.m22 = scale;
  _matrix = matrix_multiply(scam, _matrix);
  SET_IDENTITY(self, NO);
  SET_FLIP_Y(self, NO);
  check();
}

/**
 * Scales the X axis of the receiver's transformation matrix 
 * by scaleX and the Y axis of the transformation matrix by scaleY.
 */
- (void) scaleXBy: (CGFloat)scaleX yBy: (CGFloat)scaleY
{
  if (IS_IDENTITY(self) && scaleX == 1.0)
    {
      if (scaleY == 1.0)
        {
	  return;	// no scaling
	}
      if (scaleY == -1.0)
	{
	  D = -1.0;
	  SET_FLIP_Y(self, YES);
	  SET_IDENTITY(self, NO);
	  return;
	}
    }

  if (IS_FLIP_Y(self) && scaleX == 1.0)
    {
      if (scaleY == 1.0)
        {
	  return;	// no scaling
	}
      if (scaleY == -1.0)
	{
	  D = 1.0;
	  SET_FLIP_Y(self, NO);
	  SET_IDENTITY(self, YES);
	  return;
	}
    }

  A *= scaleX;
  B *= scaleX;
  C *= scaleY;
  D *= scaleY;
  SET_IDENTITY(self, NO);
  SET_FLIP_Y(self, NO);
}

/**
 * <p>
 * Sets the structure which represents the matrix of the reciever. 
 * The struct is of the form:</p>
 * <p>{m11, m12, m21, m22, tX, tY}</p>
 */
- (void) setTransformStruct: (NSAffineTransformStruct)val
{
  _matrix = val;
  SET_IDENTITY(self, NO);
  SET_FLIP_Y(self, NO);
  if (A == 1.0 && B == 0.0 && C == 0.0)
    {
      if (D == 1.0)
	{
	  SET_IDENTITY(self, YES);
	}
      else if (D == -1.0)
	{
	  SET_FLIP_Y(self, YES);
	}
    }
  check();
}

/**
 * Transforms a single point based on the transformation matrix.
 * Returns the resulting point.
 */
- (NSPoint) transformPoint: (NSPoint)aPoint
{
  NSPoint new;

  if (IS_IDENTITY(self))
    {
      new.x = TX + aPoint.x;
      new.y = TY + aPoint.y;
    }
  else if (IS_FLIP_Y(self))
    {
      new.x = TX + aPoint.x;
      new.y = TY - aPoint.y;
    }
  else
    {
      new.x = A * aPoint.x + C * aPoint.y + TX;
      new.y = B * aPoint.x + D * aPoint.y + TY;
    }

  return new;
}

/**
 * Transforms the NSSize represented by aSize using the reciever's 
 * transformation matrix.  Returns the resulting NSSize.<br />
 * NB. A transform can result in negative size components ... so calling
 * code should check for and deal with that situation.
 */
- (NSSize) transformSize: (NSSize)aSize
{
  if (IS_IDENTITY(self))
    {
      return aSize;
    }
  else
    {
      NSSize new;

      if (IS_FLIP_Y(self))
        {
	  new.width = aSize.width;
	  new.height = -aSize.height;
	}
      else
        {
	  new.width = A * aSize.width + C * aSize.height;
	  new.height = B * aSize.width + D * aSize.height;
	}
      return new;
    }
}

/**
 * <p>
 * Returns the <code>NSAffineTransformStruct</code> structure 
 * which represents the matrix of the reciever. 
 * The struct is of the form:</p>
 * <p>{m11, m12, m21, m22, tX, tY}</p>
 */
- (NSAffineTransformStruct) transformStruct
{
  return _matrix;
}

/**
 * Applies the translation specified by tranX and tranY to the receiver's
 * matrix.
 * Points transformed by the reciever's matrix after this operation will 
 * be shifted in position based on the specified translation.
 */
- (void) translateXBy: (CGFloat)tranX  yBy: (CGFloat)tranY
{
  if (IS_IDENTITY(self))
    {
      TX += tranX;
      TY += tranY;
    }
  else if (IS_FLIP_Y(self))
    {
      TX += tranX;
      TY -= tranY;
    }
  else
    {
      TX += A * tranX + C * tranY;
      TY += B * tranX + D * tranY;
    }
  check();
}

/* GUESS: the copy takes the matrix only. A subclass's instance variables are neither copied nor set up by its -init. */
- (id) copyWithZone: (NSZone*)zone
{
  return [[[self class] allocWithZone: zone] initWithTransform: self];
}

- (BOOL) isEqual: (id)anObject
{
  if (anObject == self)
    {
      return YES;
    }
  if (YES == [anObject isKindOfClass: [NSAffineTransform class]])
    {
      NSAffineTransformStruct	m = [self transformStruct];
      NSAffineTransformStruct	o = [anObject transformStruct];

      // Field-wise comparison, so that 0 and -0 are equal and NaN is not.
      return (o.m11 == m.m11 && o.m12 == m.m12 && o.m21 == m.m21 && o.m22 == m.m22
        && o.tX == m.tX && o.tY == m.tY);
    }
  return NO;
}

- (NSUInteger) hash
{
  NSAffineTransformStruct m = [self transformStruct];
  // Equal transforms must hash equally, so hash the values at float
  // precision and map -0 to 0 (adding 0 does that).
  float f[6] = { m.m11 + 0.0, m.m12 + 0.0, m.m21 + 0.0, m.m22 + 0.0, m.tX + 0.0, m.tY + 0.0 };
  NSUInteger h = 0;
  int i;

  for (i = 0; i < 6; i++)
    {
      uint32_t bits;

      memcpy(&bits, &f[i], sizeof(bits));
      h = h * 31 + bits;
    }
  return h;
}

+ (BOOL) supportsSecureCoding
{
  return YES;
}

/* The keyed archive stores the matrix in one NSTransformStruct data value
 * made of big-endian IEEE floats, in the shortest of these forms (the same
 * ones macOS writes, and decodes):
 *   - no value at all for the identity matrix,
 *   - 9 bytes: kind byte 1 and tX tY for a pure translation,
 *   - 9 bytes: kind byte 2 and m11 m22 for a pure scale (no translation),
 *   - 16 bytes: m11 m22 tX tY when there is no shear,
 *   - 24 bytes: m11 m12 m21 m22 tX tY.
 * The form is chosen from the matrix values themselves. The _isIdentity
 * and _isFlipY flags only describe the 2x2 part and say nothing about
 * the translation, so they must not be used for this. */
enum
{
  KindTranslation = 1,
  KindScale = 2
};

static float
decodeBigFloat(const uint8_t *bytes)
{
  uint32_t bits;
  float f;

  memcpy(&bits, bytes, sizeof(bits));
  bits = OSSwapBigToHostInt32(bits);
  memcpy(&f, &bits, sizeof(f));
  return f;
}

static void
encodeBigFloat(uint8_t *bytes, float f)
{
  uint32_t bits;

  memcpy(&bits, &f, sizeof(bits));
  bits = OSSwapHostToBigInt32(bits);
  memcpy(bytes, &bits, sizeof(bits));
}

- (id) initWithCoder: (NSCoder*)aCoder
{
  self = [super init];
  if (self == nil)
    {
      return nil;
    }
  if (aCoder == nil)
    {
      [self release];
      return nil;
    }

  volatile BOOL valid = YES;

  @try
    {
      NSAffineTransformStruct replace = identityTransform;

      if ([aCoder allowsKeyedCoding])
        {
          if ([aCoder containsValueForKey: @"NSTransformStruct"])
            {
              NSUInteger length = 0;
              const uint8_t *data;

              data = [aCoder decodeBytesForKey: @"NSTransformStruct"
                                  returnedLength: &length];
              if (data == NULL)
                {
                  valid = NO;
                  [aCoder failWithError: [NSError errorWithDomain: NSCocoaErrorDomain
                                                             code: NSCoderReadCorruptError
                                                         userInfo: nil]];
                }
              else if (length == 9)
                {
                  float f = decodeBigFloat(data + 1);
                  float g = decodeBigFloat(data + 5);

                  if (data[0] == KindTranslation)
                    {
                      replace.tX = f;
                      replace.tY = g;
                    }
                  else if (data[0] == KindScale)
                    {
                      replace.m11 = f;
                      replace.m22 = g;
                    }
                  else
                    {
                      valid = NO;
                      [aCoder failWithError: [NSError errorWithDomain: NSCocoaErrorDomain
                                                                 code: NSCoderReadCorruptError
                                                             userInfo: nil]];
                    }
                }
              else if (16 == length)
                {
                  replace.m11 = decodeBigFloat(data);
                  replace.m22 = decodeBigFloat(data + 4);
                  replace.tX = decodeBigFloat(data + 8);
                  replace.tY = decodeBigFloat(data + 12);
                }
              else if (24 == length)
                {
                  replace.m11 = decodeBigFloat(data);
                  replace.m12 = decodeBigFloat(data + 4);
                  replace.m21 = decodeBigFloat(data + 8);
                  replace.m22 = decodeBigFloat(data + 12);
                  replace.tX = decodeBigFloat(data + 16);
                  replace.tY = decodeBigFloat(data + 20);
                }
              else
                {
                  valid = NO;
                  [aCoder failWithError: [NSError errorWithDomain: NSCocoaErrorDomain
                                                             code: NSCoderReadCorruptError
                                                         userInfo: nil]];
                }
            }
        }
      else
        {
          // Sequential archives hold six floats: m11 m12 m21 m22 tX tY.
          float s[6] = { 1.0f, 0.0f, 0.0f, 1.0f, 0.0f, 0.0f };

          [aCoder decodeArrayOfObjCType: @encode(float) count: 6 at: s];
          replace.m11 = s[0];
          replace.m12 = s[1];
          replace.m21 = s[2];
          replace.m22 = s[3];
          replace.tX = s[4];
          replace.tY = s[5];
        }

      if (valid)
        {
          [self setTransformStruct: replace];
        }
    }
  @catch (id exc)
    {
      [self release];
      @throw;
    }

  if (!valid)
    {
      [self release];
      return nil;
    }
  return self;
}

- (void) encodeWithCoder: (NSCoder*)aCoder
{
  NSAffineTransformStruct m = [self transformStruct];

  if ([aCoder allowsKeyedCoding])
    {
      uint8_t bytes[24];
      NSUInteger length;
      BOOL noShear = (m.m12 == 0 && m.m21 == 0);

      if (noShear && m.m11 == 1 && m.m22 == 1 && m.tX == 0 && m.tY == 0)
        {
          return;
        }
      if (noShear && m.m11 == 1 && m.m22 == 1)
        {
          bytes[0] = KindTranslation;
          encodeBigFloat(bytes + 1, m.tX);
          encodeBigFloat(bytes + 5, m.tY);
          length = 9;
        }
      else if (noShear && m.tX == 0 && m.tY == 0)
        {
          bytes[0] = KindScale;
          encodeBigFloat(bytes + 1, m.m11);
          encodeBigFloat(bytes + 5, m.m22);
          length = 9;
        }
      else if (noShear)
        {
          encodeBigFloat(bytes, m.m11);
          encodeBigFloat(bytes + 4, m.m22);
          encodeBigFloat(bytes + 8, m.tX);
          encodeBigFloat(bytes + 12, m.tY);
          length = 16;
        }
      else
        {
          encodeBigFloat(bytes, m.m11);
          encodeBigFloat(bytes + 4, m.m12);
          encodeBigFloat(bytes + 8, m.m21);
          encodeBigFloat(bytes + 12, m.m22);
          encodeBigFloat(bytes + 16, m.tX);
          encodeBigFloat(bytes + 20, m.tY);
          length = 24;
        }
      [aCoder encodeBytes: bytes length: length forKey: @"NSTransformStruct"];
    }
  else
    {
      float s[6] = { m.m11, m.m12, m.m21, m.m22, m.tX, m.tY };

      [aCoder encodeArrayOfObjCType: @encode(float) count: 6 at: s];
    }
}

@end /* NSAffineTransform */

