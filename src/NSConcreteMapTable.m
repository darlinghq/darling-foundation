/** Implementation of NSMapTable for GNUStep
   Copyright (C) 2009 Free Software Foundation, Inc.

   Written by:  Richard Frith-Macdonald <rfm@gnu.org>
   Date: Feb 2009

   Based on original o_map code by Albin L. Jones <Albin.L.Jones@Dartmouth.EDU>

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

   $Date: 2008-06-08 11:38:33 +0100 (Sun, 08 Jun 2008) $ $Revision: 26606 $
   */

#import "common.h"

#import "Foundation/NSArray.h"
#import "Foundation/NSAutoreleasePool.h"
#import "Foundation/NSDictionary.h"
#import "Foundation/NSEnumerator.h"
#import "Foundation/NSException.h"
#import "Foundation/NSCoder.h"
#import "Foundation/NSMapTable.h"
#import "Foundation/NSHashTable.h"
#import "NSConcreteHashTableInternal.h"
#import "NSPointerFunctionsInternal.h"
#import "NSPointerFunctionsArchiving.h"

#import "NSPointerFunctions.h"
#import "NSCallBacks.h"
#import <objc/runtime.h>

#define NSWarnFLog(fmt, ...)
#define NSWarnMLog(fmt, ...)

static Class	concreteClass = Nil;
static unsigned instanceSize = 0;

#define GS_CONSUMED(x)

/* Here is the interface for the concrete class as used by the functions.
 */

typedef struct _GSIMapBucket GSIMapBucket_t;
typedef struct _GSIMapNode GSIMapNode_t;
typedef GSIMapBucket_t *GSIMapBucket;
typedef GSIMapNode_t *GSIMapNode;

@interface	NSConcreteMapTable : NSMapTable
{
@public
  NSZone	*zone;
  size_t	nodeCount;	/* Number of used nodes in map.	*/
  size_t	bucketCount;	/* Number of buckets in map.	*/
  GSIMapBucket	buckets;	/* Array of buckets.		*/
  GSIMapNode	freeNodes;	/* List of unused nodes.	*/
  GSIMapNode	*nodeChunks;	/* Chunks of allocated memory.	*/
  size_t	chunkCount;	/* Number of chunks in array.	*/
  size_t	increment;	/* Amount to grow by.		*/
  unsigned long	version;	/* For fast enumeration.	*/
  BOOL		legacy;		/* old style callbacks?		*/
  union {
    struct {
      PFInfo	k;
      PFInfo	v;
    } pf;
    struct {
      NSMapTableKeyCallBacks k;
      NSMapTableValueCallBacks v;
    } old;
  }cb;
}
@end

#define	GSI_MAP_TABLE_T	NSConcreteMapTable
#define	GSI_MAP_TABLE_S	instanceSize

#define	GSI_MAP_KTYPES	GSUNION_PTR | GSUNION_OBJ
#define	GSI_MAP_VTYPES	GSUNION_PTR | GSUNION_OBJ
#define GSI_MAP_HASH(M, X)\
 (M->legacy ? M->cb.old.k.hash(M, X.ptr) \
 : pointerFunctionsHash(&M->cb.pf.k, X.ptr))
#define GSI_MAP_EQUAL(M, X, Y)\
 (M->legacy ? M->cb.old.k.isEqual(M, X.ptr, Y.ptr) \
 : pointerFunctionsEqual(&M->cb.pf.k, X.ptr, Y.ptr))
#define GSI_MAP_RELEASE_KEY(M, X)\
 (M->legacy ? M->cb.old.k.release(M, X.ptr) \
 : pointerFunctionsRelinquish(&M->cb.pf.k, &X.ptr))
#define GSI_MAP_RETAIN_KEY(M, X)\
 (M->legacy ? M->cb.old.k.retain(M, X.ptr) \
 : pointerFunctionsAcquire(&M->cb.pf.k, &X.ptr, X.ptr))
#define GSI_MAP_RELEASE_VAL(M, X)\
 (M->legacy ? M->cb.old.v.release(M, X.ptr) \
 : pointerFunctionsRelinquish(&M->cb.pf.v, &X.ptr))
#define GSI_MAP_RETAIN_VAL(M, X)\
 (M->legacy ? M->cb.old.v.retain(M, X.ptr) \
 : pointerFunctionsAcquire(&M->cb.pf.v, &X.ptr, X.ptr))

/* 2013-05-25 Here are the macros originally added for GC/ARC ...
 * but they caused map table entries to be doubly retained :-(
 * The question is, are the new versions I hacked in below to
 * fix this correct?
 
#define GSI_MAP_WRITE_KEY(M, addr, x) \
	if (M->legacy) \
	  *(addr) = x;\
	else\
	  pointerFunctionsAssign(&M->cb.pf.k, (void**)addr, (x).obj);
#define GSI_MAP_WRITE_VAL(M, addr, x) \
	if (M->legacy) \
	  *(addr) = x;\
	else\
	  pointerFunctionsAssign(&M->cb.pf.v, (void**)addr, (x).obj);
*/
#define GSI_MAP_WRITE_KEY(M, addr, x) \
	if (M->legacy) \
          *(addr) = x;\
	else\
	  *(id*)(addr) = (x).obj;
#define GSI_MAP_WRITE_VAL(M, addr, x) \
	if (M->legacy) \
          *(addr) = x;\
	else\
	  *(id*)(addr) = (x).obj;
#define GSI_MAP_READ_KEY(M,addr) \
	(M->legacy ? *(addr)\
	  : (typeof(*addr))pointerFunctionsRead(&M->cb.pf.k, (void**)addr))
#define GSI_MAP_READ_VALUE(M,addr) \
	(M->legacy ? *(addr)\
	  : (typeof(*addr))pointerFunctionsRead(&M->cb.pf.v, (void**)addr))
#define GSI_MAP_KEY_IS_EMPTY(M, node) \
        (M->legacy ? NO \
          : pointerFunctionsWeakSlotIsEmpty(&M->cb.pf.k, &(node)->key.ptr))
#define GSI_MAP_VAL_IS_EMPTY(M, node) \
        (M->legacy ? NO \
          : pointerFunctionsWeakSlotIsEmpty(&M->cb.pf.v, &(node)->value.ptr))
#define GSI_MAP_KEY_ZEROED(M) \
        (M->legacy ? NO \
          : memoryType(M->cb.pf.k.options, NSPointerFunctionsWeakMemory))
#define GSI_MAP_VAL_ZEROED(M) \
        (M->legacy ? NO \
          : memoryType(M->cb.pf.v.options, NSPointerFunctionsWeakMemory))
#define GSI_MAP_ZEROED(M) \
        (GSI_MAP_KEY_ZEROED(M) || GSI_MAP_VAL_ZEROED(M))

#define	GSI_MAP_ENUMERATOR	NSMapEnumerator

#include "GSIMap.h"

/* Replaces the value of node n, which is already in table t, by value.
 * A weakly held value is unregistered on the slot itself: the weak barrier
 * records the slot address, so releasing it on a copy leaves the slot
 * registered.  Any other value is retained before the old one is released,
 * so that a new value kept alive only by the old one survives.
 */
static void
replaceNodeValue(GSIMapTable t, GSIMapNode n, GSIMapVal value)
{
  if (t->legacy == NO && memoryType(t->cb.pf.v.options, NSPointerFunctionsWeakMemory))
    {
      GSI_MAP_RELEASE_VAL(t, n->value);
      n->value = value;
      GSI_MAP_RETAIN_VAL(t, n->value);
    }
  else
    {
      GSIMapVal	tmp = n->value;

      GSI_MAP_RETAIN_VAL(t, value);
      n->value = value;
      GSI_MAP_RELEASE_VAL(t, tmp);
    }
}

/**** Function Implementations ****/

/**
 * Returns an array of all the keys in the table.
 * NB. The table <em>must</em> contain objects for its keys.
 */
NSArray *
NSAllMapTableKeys(NSMapTable *table)
{
  NSMutableArray	*keyArray;
  NSMapEnumerator	enumerator;
  id			key = nil;
  void			*dummy;

  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
      return nil;
    }

  /* Create our mutable key array. */
  keyArray = [NSMutableArray arrayWithCapacity: NSCountMapTable(table)];

  /* Get an enumerator for TABLE. */
  enumerator = NSEnumerateMapTable(table);

  /* Step through TABLE... */
  while (NSNextMapEnumeratorPair(&enumerator, (void **)(&key), &dummy))
    {
      [keyArray addObject: key];
    }
  NSEndMapTableEnumeration(&enumerator);
  return keyArray;
}

/**
 * Returns an array of all the values in the table.
 * NB. The table <em>must</em> contain objects for its values.
 */
NSArray *
NSAllMapTableValues(NSMapTable *table)
{
  NSMapEnumerator	enumerator;
  NSMutableArray	*valueArray;
  id			value = nil;
  void			*dummy;

  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
      return nil;
    }

  /* Create our mutable value array. */
  valueArray = [NSMutableArray arrayWithCapacity: NSCountMapTable(table)];

  /* Get an enumerator for TABLE. */
  enumerator = NSEnumerateMapTable(table);

  /* Step through TABLE... */
  while (NSNextMapEnumeratorPair(&enumerator, &dummy, (void **)(&value)))
    {
      [valueArray addObject: value];
    }
  NSEndMapTableEnumeration(&enumerator);
  return valueArray;
}

static BOOL
equalPointers(const void *item1, const void *item2,
  NSUInteger (*size)(const void *item))
{
  return (item1 == item2) ? YES : NO;
}

/* A guess: nothing says whether legacy values are objects, so this infers it
 * from the callbacks. */
static BOOL
compareLegacyMapValues(NSConcreteMapTable *c1, void *v1, void *v2)
{
  if (v1 == 0 || v2 == 0)
    {
      return (v1 == v2);
    }
  if ((c1->cb.old.v.retain == NSObjectMapValueCallBacks.retain
        && c1->cb.old.v.release == NSObjectMapValueCallBacks.release)
      || c1->cb.old.v.describe == NSObjectMapValueCallBacks.describe
      || c1->cb.old.v.describe == NSNonRetainedObjectMapValueCallBacks.describe)
    {
      return [(id)v1 isEqual: (id)v2];
    }
  return (v1 == v2);
}

/**
 * Compares the two map tables for equality.
 * If the tables are different sizes, returns NO.
 * Otherwise, compares the keys and corresponding values
 * in the two map tables and returns NO if they differ.
 */
BOOL
NSCompareMapTables(NSMapTable *table1, NSMapTable *table2)
{
  if (table1 == table2)
    {
      return YES;
    }
  if (table1 == nil)
    {
      NSWarnFLog(@"Null first argument supplied");
      return NO;
    }
  if (table2 == nil)
    {
      NSWarnFLog(@"Null second argument supplied");
      return NO;
    }

  /* macOS finds two tables with weak members unequal, whatever they hold. */
  if ((object_getClass(table1) == concreteClass
       && GSI_MAP_ZEROED(((NSConcreteMapTable*)table1)))
    || (object_getClass(table2) == concreteClass
       && GSI_MAP_ZEROED(((NSConcreteMapTable*)table2))))
    {
      return NO;
    }

  if ([table1 count] != [table2 count])
    {
      return NO;
    }

  if (object_getClass(table1) != concreteClass
    && object_getClass(table2) == concreteClass)
    {
      id	t = table1;

      table1 = table2;
      table2 = t;
    }

  if (object_getClass(table1) == concreteClass)
    {
      NSConcreteMapTable	*c1 = (NSConcreteMapTable*)table1;
      GSIMapTable	t1 = (GSIMapTable)table1;
      BOOL		result = YES;
      NSMapEnumerator	enumerator;
      GSIMapNode	n1;

      enumerator = GSIMapEnumeratorForMap(t1);
      if (object_getClass(table2) == concreteClass)
	{
	  GSIMapTable	t2 = (GSIMapTable)table2;
    
	  while ((n1 = GSIMapEnumeratorNextNode(&enumerator)) != 0)
	    {
	      GSIMapKey		k1 = GSI_MAP_READ_KEY(t1, &n1->key);
	      GSIMapVal		v1 = GSI_MAP_READ_VALUE(t1, &n1->value);
	      GSIMapNode	n2;

	      if ((GSI_MAP_KEY_ZEROED(t1) && k1.addr == 0)
		|| (GSI_MAP_VAL_ZEROED(t1) && v1.addr == 0))
		{
		  result = NO;
		  break;
		}
	      n2 = GSIMapNodeForKey(t2, k1);
	      if (n2 == 0)
		{
		  result = NO;
		}
	      else
		{
		  GSIMapVal	v2 = GSI_MAP_READ_VALUE(t2, &n2->value);

		  if (GSI_MAP_VAL_ZEROED(t2) && v2.addr == 0)
		    {
		      result = NO;
		    }
		  else if (c1->legacy)
		    {
		      result = compareLegacyMapValues(c1, v1.ptr, v2.ptr);
		    }
		  else if (v1.ptr == 0 || v2.ptr == 0)
		    {
		      result = (v1.ptr == v2.ptr);
		    }
		  else
		    {
		      result = pointerFunctionsEqual(&c1->cb.pf.v, v1.ptr, v2.ptr);
		    }
		}
	      if (result == NO)
		{
		  break;
		}
	    }
	}
      else
	{
	  while ((n1 = GSIMapEnumeratorNextNode(&enumerator)) != 0)
	    {
	      GSIMapKey	k1 = GSI_MAP_READ_KEY(t1, &n1->key);
	      GSIMapVal	v1 = GSI_MAP_READ_VALUE(t1, &n1->value);
	      void	*v2 = 0;

	      if ((GSI_MAP_KEY_ZEROED(t1) && k1.addr == 0)
		|| (GSI_MAP_VAL_ZEROED(t1) && v1.addr == 0))
		{
		  result = NO;
		  break;
		}
	      if (NSMapMember(table2, k1.ptr, 0, &v2) == NO)
		{
		  result = NO;
		}
	      else if (c1->legacy)
		{
		  result = compareLegacyMapValues(c1, v1.ptr, v2);
		}
	      else if (v1.ptr == 0 || v2 == 0)
		{
		  result = (v1.ptr == v2);
		}
	      else
		{
		  result = pointerFunctionsEqual(&c1->cb.pf.v, v1.ptr, v2);
		}
	      if (result == NO)
		{
		  break;
		}
	    }
	}
      GSIMapEndEnumerator((GSIMapEnumerator)&enumerator);
      return result;
    }
  else
    {
      BOOL		result = YES;
      NSMapEnumerator	enumerator;
      void		*k1;
      void		*v1;
      NSPointerFunctions	*pf;
      BOOL (*isEqualFunction)(const void *item1, const void *item2,
        NSUInteger (*size)(const void *item));
      NSUInteger (*sizeFunction)(const void *item);

      /* Get functions needed for comparison.
       */
      pf = [table1 valuePointerFunctions];
      isEqualFunction = [pf isEqualFunction];
      sizeFunction = [pf sizeFunction];
      if (isEqualFunction == 0) isEqualFunction = equalPointers;

      enumerator = NSEnumerateMapTable(table1);
      while (NSNextMapEnumeratorPair(&enumerator, &k1, &v1) == YES)
	{
	  void	*v2 = 0;

	  if (NSMapMember(table2, k1, 0, &v2) == NO)
	    {
	      result = NO;
	      break;
	    }
	  if (v1 == 0 || v2 == 0)
	    {
	      if (v1 != v2)
		{
		  result = NO;
		  break;
		}
	    }
	  else if ((*isEqualFunction)(v1, v2, sizeFunction) == NO)
	    {
	      result = NO;
	      break;
	    }
	}
      NSEndMapTableEnumeration(&enumerator);
      return result;
    }
}

/**
 * Copy the supplied map table.<br />
 * Returns a map table, space for which is allocated in zone, which
 * has (newly retained) copies of table's keys and values.  As always,
 * if zone is 0, then NSDefaultMallocZone() is used.
 */
NSMapTable *
NSCopyMapTableWithZone(NSMapTable *table, NSZone *zone)
{
  GSIMapTable	o = (GSIMapTable)table;
  GSIMapTable	t;
  GSIMapNode	n;

  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
      return 0;
    }
  if (concreteClass == Nil)
    {
      [NSConcreteMapTable class];
    }
  if (object_getClass(table) == concreteClass)
    {
      NSMapEnumerator	enumerator;

      t = (GSIMapTable)[concreteClass allocWithZone: zone];
      t->legacy = o->legacy;
      if (t->legacy == YES)
	{
	  t->cb.old.k = o->cb.old.k;
	  t->cb.old.v = o->cb.old.v;
	}
      else
	{
	  t->cb.pf.k = o->cb.pf.k;
	  t->cb.pf.v = o->cb.pf.v;
	}
      GSIMapInitWithZoneAndCapacity(t, zone, o->nodeCount);

      enumerator = GSIMapEnumeratorForMap(o);
      while ((n = GSIMapEnumeratorNextNode(&enumerator)) != 0)
	{
	  GSIMapKey	k = GSI_MAP_READ_KEY(o, &n->key);
	  GSIMapVal	v = GSI_MAP_READ_VALUE(o, &n->value);

	  if ((GSI_MAP_KEY_ZEROED(o) && k.addr == 0)
	    || (GSI_MAP_VAL_ZEROED(o) && v.addr == 0))
	    {
	      continue;
	    }
	  GSIMapAddPair(t, k, v);
	}
      GSIMapEndEnumerator((GSIMapEnumerator)&enumerator);
    }
  else
    {
      NSEnumerator	*enumerator;
      id		k;

      t = (GSIMapTable)[[concreteClass allocWithZone: zone]
	initWithKeyPointerFunctions: [table keyPointerFunctions]
	      valuePointerFunctions: [table valuePointerFunctions]
			   capacity: [table count]];
      enumerator = [table keyEnumerator];
      while ((k = [enumerator nextObject]) != nil)
	{
	  id	v = [table objectForKey: k];

	  if (v != nil)
	    {
	      GSIMapAddPair(t, (GSIMapKey)k, (GSIMapVal)v);
	    }
	}
    }

  return (NSMapTable*)t;
}

/**
 * Returns the number of key/value pairs in the table.
 */
NSUInteger
NSCountMapTable(NSMapTable *table)
{
  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
      return 0;
    }
  if (object_getClass(table) == concreteClass)
    {
      return ((GSIMapTable)table)->nodeCount;
    }
  return [table count];
}

/**
 * Create a new map table by calling NSCreateMapTableWithZone() using
 * NSDefaultMallocZone().<br />
 * Returns a (pointer to) an NSMapTable space for which is allocated
 * in the default zone.  If capacity is small or 0, then the returned
 * table has a reasonable capacity.
 */
NSMapTable *
NSCreateMapTable(
  NSMapTableKeyCallBacks keyCallBacks,
  NSMapTableValueCallBacks valueCallBacks,
  NSUInteger capacity)
{
  return NSCreateMapTableWithZone(keyCallBacks, valueCallBacks,
    capacity, NSDefaultMallocZone());
}

/**
 * Create a new map table using the supplied callbacks structures.
 * If any functions in the callback structures are null the default
 * values are used ... as for non-owned pointers.<br />
 * Of course, if you send 0 for zone, then the map table will be
 * created in NSDefaultMallocZone().<br />
 * The table will be created with the specified capacity ... ie ready
 * to hold at least that many items.
 */
NSMapTable *
NSCreateMapTableWithZone(
  NSMapTableKeyCallBacks k,
  NSMapTableValueCallBacks v,
  NSUInteger capacity,
  NSZone *zone)
{
  GSIMapTable	table;

  if (concreteClass == Nil)
    {
      [NSConcreteMapTable class];	// Force +initialize
      NSCAssert(concreteClass != Nil, NSInternalInconsistencyException);
    }
  table = (GSIMapTable)[concreteClass allocWithZone: zone];

  if (k.hash == 0)
    k.hash = NSNonOwnedPointerMapKeyCallBacks.hash;
  if (k.isEqual == 0)
    k.isEqual = NSNonOwnedPointerMapKeyCallBacks.isEqual;
  if (k.retain == 0)
    k.retain = NSNonOwnedPointerMapKeyCallBacks.retain;
  if (k.release == 0)
    k.release = NSNonOwnedPointerMapKeyCallBacks.release;
  if (k.describe == 0)
    k.describe = NSNonOwnedPointerMapKeyCallBacks.describe;

  if (v.retain == 0)
    v.retain = NSNonOwnedPointerMapValueCallBacks.retain;
  if (v.release == 0)
    v.release = NSNonOwnedPointerMapValueCallBacks.release;
  if (v.describe == 0)
    v.describe = NSNonOwnedPointerMapValueCallBacks.describe;

  table->legacy = YES;
  table->cb.old.k = k;
  table->cb.old.v = v;

  GSIMapInitWithZoneAndCapacity(table, zone, capacity);

  return (NSMapTable*)table;
}

/**
 * Function to be called when finished with the enumerator.
 * This permits memory used by the enumerator to be released!
 */
void
NSEndMapTableEnumeration(NSMapEnumerator *enumerator)
{
  if (enumerator == 0)
    {
      NSWarnFLog(@"Null enumerator argument supplied");
      return;
    }
  if (enumerator->map != 0)
    {
      /* The 'map' field is non-null, so this NSMapEnumerator is actually
       * a GSIMapEnumerator.
       */
      GSIMapEndEnumerator((GSIMapEnumerator)enumerator);
    }
  else if (enumerator->node != 0)
    {
      /* The 'map' field is null but the 'node' field is not, so the
       * NSMapEnumerator structure actually contains an NSEnumerator
       * in the 'node' field, and the map table being enumerated in the
       * 'bucket' field.
       */
      [(id)enumerator->node release];
      memset(enumerator, '\0', sizeof(NSMapEnumerator));
    }
}

/**
 * Return an enumerator for stepping through a map table using the
 * NSNextMapEnumeratorPair() function.
 */
NSMapEnumerator
NSEnumerateMapTable(NSMapTable *table)
{
  if (table == nil)
    {
      NSMapEnumerator	v = {0, 0, 0};

      NSWarnFLog(@"Null table argument supplied");
      return v;
    }
  if (object_getClass(table) == concreteClass)
    {
      return GSIMapEnumeratorForMap((GSIMapTable)table);
    }
  else
    {
      NSMapEnumerator	v = {0, 0, 0};
      NSEnumerator	*e = [[table keyEnumerator] retain];

      v.node = (void*)e;
      GS_CONSUMED(e)
      v.bucket = (unsigned long)(uintptr_t)table;
      return v;
    }
}

/**
 * Destroy the map table and release its contents.<br />
 * Releases all the keys and values of table (using the key and
 * value callbacks specified at the time of table's creation),
 * and then proceeds to deallocate the space allocated for table itself.
 */
void
NSFreeMapTable(NSMapTable *table)
{
  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
    }
  else
    {
      [table release];
    }
}

/**
 * Returns the value for the specified key, or a null pointer if the
 * key is not found in the table.
 */
void *
NSMapGet(NSMapTable *table, const void *key)
{
  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
      return 0;
    }
  if (object_getClass(table) == concreteClass)
    {
      GSIMapTable	t = (GSIMapTable)table;
      GSIMapNode	n;

      n = GSIMapNodeForKey(t, (GSIMapKey)key);
      if (n == 0)
	{
	  return 0;
	}
      else
	{
	  return GSI_MAP_READ_VALUE(t, &n->value).ptr;
	}
    }
  else
    {
      return [table objectForKey: (id)key];
    }
}

/**
 * Adds the key and value to table.<br />
 * If an equal key is already in table, replaces its mapped value
 * with the new one, without changing the key itself.<br />
 * If key is equal to the notAKeyMarker field of the table's
 * NSMapTableKeyCallBacks, raises an NSInvalidArgumentException.
 */
void
NSMapInsert(NSMapTable *table, const void *key, const void *value)
{
  if (table == nil)
    {
      [NSException raise: NSInvalidArgumentException
		  format: @"Attempt to place key-value in null table"];
    }
  if (object_getClass(table) == concreteClass)
    {
      GSIMapTable	t = (GSIMapTable)table;
      GSIMapNode	n;

      if (t->legacy == YES)
	{
	  if (key == t->cb.old.k.notAKeyMarker)
	    {
	      [NSException raise: NSInvalidArgumentException
		          format: @"Attempt to place notAKeyMarker in map"];
	    }
	}
      else if (key == 0)
	{
	  [NSException raise: NSInvalidArgumentException
		      format: @"Attempt to place nil key in map"];
	}
      n = GSIMapNodeForKey(t, (GSIMapKey)key);
      if (n == 0)
	{
	  GSIMapAddPair(t, (GSIMapKey)key, (GSIMapVal)value);
	  t->version++;
	}
      else if (n->value.ptr != value)
	{
	  replaceNodeValue(t, n, (GSIMapVal)value);
	  t->version++;
	}
    }
  else
    {
      [table setObject: (id)value forKey: (id)key];
    }
}

/**
 * Adds the key and value to table and returns nul.<br />
 * If an equal key is already in table, returns the old key
 * instead of adding the new key-value pair.<br />
 * If key is equal to the notAKeyMarker field of the table's
 * NSMapTableKeyCallBacks, raises an NSInvalidArgumentException.
 */
void *
NSMapInsertIfAbsent(NSMapTable *table, const void *key, const void *value)
{
  if (table == nil)
    {
      [NSException raise: NSInvalidArgumentException
		  format: @"Attempt to place key-value in null table"];
    }
  if (object_getClass(table) == concreteClass)
    {
      GSIMapTable	t = (GSIMapTable)table;
      GSIMapNode	n;

      if (t->legacy == YES)
	{
	  if (key == t->cb.old.k.notAKeyMarker)
	    {
	      [NSException raise: NSInvalidArgumentException
		format: @"Attempt to place notAKeyMarker in map table"];
	    }
	}
      else if (key == 0)
	{
	  [NSException raise: NSInvalidArgumentException
		      format: @"Attempt to place nil key in map"];
	}
      n = GSIMapNodeForKey(t, (GSIMapKey)key);
      if (n != 0)
	{
	  void	*foundKey = GSI_MAP_READ_KEY(t, &n->key).ptr;

	  if (GSI_MAP_KEY_ZEROED(t) && foundKey == 0)
	    {
	      GSIMapRemoveKey(t, (GSIMapKey)key);
	      n = 0;
	    }
	  else
	    {
	      return foundKey;
	    }
	}
      GSIMapAddPair(t, (GSIMapKey)key, (GSIMapVal)value);
      t->version++;
      return 0;
    }
  else
    {
      void	*v = (void*)[table objectForKey: (id)key];

      if (v == 0)
	{
	  [table setObject: (id)value forKey: (id)key];
	  return 0;
	}
      return v;
    }
}

/**
 * Adds the key and value to table and returns nul.<br />
 * If an equal key is already in table, raises an NSInvalidArgumentException.
 * <br />If key is equal to the notAKeyMarker field of the table's
 * NSMapTableKeyCallBacks, raises an NSInvalidArgumentException.
 */
void
NSMapInsertKnownAbsent(NSMapTable *table, const void *key, const void *value)
{
  if (table == nil)
    {
      [NSException raise: NSInvalidArgumentException
		  format: @"Attempt to place key-value in null table"];
    }
  if (object_getClass(table) == concreteClass)
    {
      GSIMapTable	t = (GSIMapTable)table;
      GSIMapNode	n;

      if (t->legacy == YES)
	{
	  if (key == t->cb.old.k.notAKeyMarker)
	    {
	      [NSException raise: NSInvalidArgumentException
		format: @"Attempt to place notAKeyMarker in map table"];
	    }
	}
      else if (key == 0)
	{
	  [NSException raise: NSInvalidArgumentException
		      format: @"Attempt to place nil key in map"];
	}
      n = GSIMapNodeForKey(t, (GSIMapKey)key);
      if (n == 0)
	{
	  GSIMapAddPair(t, (GSIMapKey)key, (GSIMapVal)value);
	  t->version++;
	}
      else
	{
	  [NSException raise: NSInvalidArgumentException
		      format: @"NSMapInsertKnownAbsent ... key not absent"];
	}
    }
  else
    {
      void	*v = (void*)[table objectForKey: (id)key];

      if (v == 0)
	{
	  [table setObject: (id)value forKey: (id)key];
	}
      else
	{
	  [NSException raise: NSInvalidArgumentException
		      format: @"NSMapInsertKnownAbsent ... key not absent"];
	}
    }
}

/**
 * Returns a flag to say whether the table contains the specified key.
 * Returns the original key and the value it maps to.<br />
 * The GNUstep implementation checks originalKey and value to see if
 * they are null pointers, and only updates them if non-null.
 */
BOOL
NSMapMember(NSMapTable *table, const void *key,
  void **originalKey, void **value)
{
  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
      return NO;
    }
  if (object_getClass(table) == concreteClass)
    {
      GSIMapTable	t = (GSIMapTable)table;
      GSIMapNode	n;

      n = GSIMapNodeForKey(t, (GSIMapKey)key);
      if (n == 0)
	{
	  return NO;
	}
      else
	{
	  GSIMapKey	foundKey = GSI_MAP_READ_KEY(t, &n->key);
	  GSIMapVal	foundVal = GSI_MAP_READ_VALUE(t, &n->value);

	  if ((GSI_MAP_KEY_ZEROED(t) && foundKey.addr == 0)
	    || (GSI_MAP_VAL_ZEROED(t) && foundVal.addr == 0))
	    {
	      return NO;
	    }
	  if (originalKey != 0)
	    {
	      *originalKey = foundKey.ptr;
	    }
	  if (value != 0)
	    {
	      *value = foundVal.ptr;
	    }
	  return YES;
	}
    }
  else
    {
      id	v = [table objectForKey: (id)key];

      if (v == nil)
	{
	  return NO;
	}
      if (originalKey != 0)
	{
	  *originalKey = (void*)key;
	}
      if (value != 0)
	{
	  *value = (void*)v;
	}
      return YES;
    }
}

/**
 * Remove the specified key from the table (if present).<br />
 * Causes the key and its associated value to be released.
 */
void
NSMapRemove(NSMapTable *table, const void *key)
{
  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
      return;
    }
  if (object_getClass(table) == concreteClass)
    {
      if (((GSIMapTable)table)->nodeCount > 0)
	{
	  GSIMapRemoveKey((GSIMapTable)table, (GSIMapKey)key);
	  ((GSIMapTable)table)->version++;
	}
    }
  else
    {
      [table removeObjectForKey: (id)key];
    }
}

/**
 * Step through the map table ... return the next key-value pair and
 * return YES, or hit the end of the table and return NO.<br />
 * The enumerator parameter is a value supplied by NSEnumerateMapTable()
 * and must be destroyed using NSEndMapTableEnumeration().<br />
 * The GNUstep implementation permits either key or value to be a
 * null pointer, and refrains from attempting to return the appropriate
 * result in that case.
 */
BOOL
NSNextMapEnumeratorPair(NSMapEnumerator *enumerator,
			void **key, void **value)
{
  if (enumerator == 0)
    {
      NSWarnFLog(@"Null enumerator argument supplied");
      return NO;
    }
  if (enumerator->map != 0)
    {
      GSIMapTable	t = (GSIMapTable)enumerator->map;
      GSIMapNode	n;

      /* The 'map' field is non-null, so this NSMapEnumerator is actually
       * a GSIMapEnumerator and we can use the GSIMap... functions to work
       * with it.
       */
      while ((n = GSIMapEnumeratorNextNode((GSIMapEnumerator)enumerator)) != 0)
	{
	  GSIMapKey	k = GSI_MAP_READ_KEY(t, &n->key);
	  GSIMapVal	v = GSI_MAP_READ_VALUE(t, &n->value);

	  if ((GSI_MAP_KEY_ZEROED(t) && k.addr == 0)
	    || (GSI_MAP_VAL_ZEROED(t) && v.addr == 0))
	    {
	      continue;
	    }
	  if (key != 0)
	    {
	      *key = k.ptr;
	    }
	  else
	    {
	      NSWarnFLog(@"Null key return address");
	    }

	  if (value != 0)
	    {
	      *value = v.ptr;
	    }
	  else
	    {
	      NSWarnFLog(@"Null value return address");
	    }
	  return YES;
	}
      return NO;
    }
  else if (enumerator->node != 0)
    {
      id	k;

      /* The 'map' field is null but the 'node' field is not, so the
       * NSMapEnumerator structure actually contains an NSEnumerator
       * in the 'node' field, and the map table being enumerated in the
       * 'bucket' field.
       */
      k = [(NSEnumerator*)enumerator->node nextObject];
      if (k == nil)
	{
	  return NO;
	}
      if (key != 0)
	{
	  *key = k;
	}
      else
	{
	  NSWarnFLog(@"Null key return address");
	}
      if (value != 0)
	{
	  *value = [(NSMapTable*)enumerator->bucket objectForKey: k];
	}
      else
	{
	  NSWarnFLog(@"Null value return address");
	}
      return YES;
    }
  else
    {
      return NO;
    }
}

/**
 * Empty the map table (releasing every key and value),
 * but preserve its capacity.
 */
void
NSResetMapTable(NSMapTable *table)
{
  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
      return;
    }
  if (object_getClass(table) == concreteClass)
    {
      if (((GSIMapTable)table)->nodeCount > 0)
	{
	  GSIMapCleanMap((GSIMapTable)table);
	  ((GSIMapTable)table)->version++;
	}
    }
  else
    {
      [table removeAllObjects];
    }
}

/**
 * Returns a string describing the table contents.<br />
 * For each key-value pair, a string of the form "key = value;\n"
 * is appended.  The appropriate describe functions are used to generate
 * the strings for each key and value.
 */
NSString *
NSStringFromMapTable(NSMapTable *table)
{
  if (table == nil)
    {
      NSWarnFLog(@"Null table argument supplied");
      return nil;
    }
  if (object_getClass(table) == concreteClass)
    {
      GSIMapTable	t = (GSIMapTable)table;
      NSMutableString	*string;
      NSMapEnumerator	enumerator;
      void		*key;
      void		*value;

      string = [NSMutableString stringWithCapacity: 0];
      enumerator = NSEnumerateMapTable(table);

      /*
       * Now, just step through the elements of the table, and add their
       * descriptions to the string.
       */
      if (t->legacy)
	{
	  while (NSNextMapEnumeratorPair(&enumerator, &key, &value) == YES)
	    {
	      [string appendFormat: @"%@ = %@;\n",
		(t->cb.old.k.describe)(table, key),
		(t->cb.old.v.describe)(table, value)];
	    }
	}
      else
	{
	  while (NSNextMapEnumeratorPair(&enumerator, &key, &value) == YES)
	    {
	      [string appendFormat: @"%@ = %@;\n",
		(t->cb.pf.k.descriptionFunction)(key),
		(t->cb.pf.v.descriptionFunction)(value)];
	    }
	}
      NSEndMapTableEnumeration(&enumerator);
      return string;
    }
  else
    {
      return [table description];
    }
}




/* These are to increase readabilty locally. */
typedef NSUInteger (*NSMT_hash_func_t)(NSMapTable *, const void *);
typedef BOOL (*NSMT_is_equal_func_t)(NSMapTable *, const void *, const void *);
typedef void (*NSMT_retain_func_t)(NSMapTable *, const void *);
typedef void (*NSMT_release_func_t)(NSMapTable *, void *);
typedef NSString *(*NSMT_describe_func_t)(NSMapTable *, const void *);


/** For keys that are pointer-sized or smaller quantities. */
const NSMapTableKeyCallBacks NSIntegerMapKeyCallBacks =
{
  (NSMT_hash_func_t) _NS_int_hash,
  (NSMT_is_equal_func_t) _NS_int_is_equal,
  (NSMT_retain_func_t) _NS_int_retain,
  (NSMT_release_func_t) _NS_int_release,
  (NSMT_describe_func_t) _NS_int_describe,
  NSNotAnIntMapKey
};

/** For backward compatibility. */
const NSMapTableKeyCallBacks NSIntMapKeyCallBacks =
{
  (NSMT_hash_func_t) _NS_int_hash,
  (NSMT_is_equal_func_t) _NS_int_is_equal,
  (NSMT_retain_func_t) _NS_int_retain,
  (NSMT_release_func_t) _NS_int_release,
  (NSMT_describe_func_t) _NS_int_describe,
  NSNotAnIntMapKey
};

/** For keys that are pointers not freed. */
const NSMapTableKeyCallBacks NSNonOwnedPointerMapKeyCallBacks =
{
  (NSMT_hash_func_t) _NS_non_owned_void_p_hash,
  (NSMT_is_equal_func_t) _NS_non_owned_void_p_is_equal,
  (NSMT_retain_func_t) _NS_non_owned_void_p_retain,
  (NSMT_release_func_t) _NS_non_owned_void_p_release,
  (NSMT_describe_func_t) _NS_non_owned_void_p_describe,
  NSNotAPointerMapKey
};

/** For keys that are pointers not freed, or 0. */
const NSMapTableKeyCallBacks NSNonOwnedPointerOrNullMapKeyCallBacks =
{
  (NSMT_hash_func_t) _NS_non_owned_void_p_hash,
  (NSMT_is_equal_func_t) _NS_non_owned_void_p_is_equal,
  (NSMT_retain_func_t) _NS_non_owned_void_p_retain,
  (NSMT_release_func_t) _NS_non_owned_void_p_release,
  (NSMT_describe_func_t) _NS_non_owned_void_p_describe,
  NSNotAPointerMapKey
};

/** For sets of objects without retaining and releasing. */
const NSMapTableKeyCallBacks NSNonRetainedObjectMapKeyCallBacks =
{
  (NSMT_hash_func_t) _NS_non_retained_id_hash,
  (NSMT_is_equal_func_t) _NS_non_retained_id_is_equal,
  (NSMT_retain_func_t) _NS_non_retained_id_retain,
  (NSMT_release_func_t) _NS_non_retained_id_release,
  (NSMT_describe_func_t) _NS_non_retained_id_describe,
  NSNotAPointerMapKey
};

/** For keys that are objects. */
const NSMapTableKeyCallBacks NSObjectMapKeyCallBacks =
{
  (NSMT_hash_func_t) _NS_id_hash,
  (NSMT_is_equal_func_t) _NS_id_is_equal,
  (NSMT_retain_func_t) _NS_id_retain,
  (NSMT_release_func_t) _NS_id_release,
  (NSMT_describe_func_t) _NS_id_describe,
  NSNotAPointerMapKey
};

/** For keys that are pointers with transfer of ownership upon insertion. */
const NSMapTableKeyCallBacks NSOwnedPointerMapKeyCallBacks =
{
  (NSMT_hash_func_t) _NS_owned_void_p_hash,
  (NSMT_is_equal_func_t) _NS_owned_void_p_is_equal,
  (NSMT_retain_func_t) _NS_owned_void_p_retain,
  (NSMT_release_func_t) _NS_owned_void_p_release,
  (NSMT_describe_func_t) _NS_owned_void_p_describe,
  NSNotAPointerMapKey
};

/** For values that are pointer-sized integer quantities. */
const NSMapTableValueCallBacks NSIntegerMapValueCallBacks =
{
  (NSMT_retain_func_t) _NS_int_retain,
  (NSMT_release_func_t) _NS_int_release,
  (NSMT_describe_func_t) _NS_int_describe
};

/** For backward compatibilty. */
const NSMapTableValueCallBacks NSIntMapValueCallBacks =
{
  (NSMT_retain_func_t) _NS_int_retain,
  (NSMT_release_func_t) _NS_int_release,
  (NSMT_describe_func_t) _NS_int_describe
};

/** For values that are pointers not freed. */
const NSMapTableValueCallBacks NSNonOwnedPointerMapValueCallBacks =
{
  (NSMT_retain_func_t) _NS_non_owned_void_p_retain,
  (NSMT_release_func_t) _NS_non_owned_void_p_release,
  (NSMT_describe_func_t) _NS_non_owned_void_p_describe
};

/** For sets of objects without retaining and releasing. */
const NSMapTableValueCallBacks NSNonRetainedObjectMapValueCallBacks =
{
  (NSMT_retain_func_t) _NS_non_retained_id_retain,
  (NSMT_release_func_t) _NS_non_retained_id_release,
  (NSMT_describe_func_t) _NS_non_retained_id_describe
};

/** For values that are objects. */
const NSMapTableValueCallBacks NSObjectMapValueCallBacks =
{
  (NSMT_retain_func_t) _NS_id_retain,
  (NSMT_release_func_t) _NS_id_release,
  (NSMT_describe_func_t) _NS_id_describe
};

/** For values that are pointers with transfer of ownership upon insertion. */
const NSMapTableValueCallBacks NSOwnedPointerMapValueCallBacks =
{
  (NSMT_retain_func_t) _NS_owned_void_p_retain,
  (NSMT_release_func_t) _NS_owned_void_p_release,
  (NSMT_describe_func_t) _NS_owned_void_p_describe
};



@interface NSConcreteMapTableKeyEnumerator : NSEnumerator
{
  NSConcreteMapTable		*table;
  GSIMapEnumerator_t		enumerator;
}
- (id) initWithMapTable: (NSConcreteMapTable*)m;
@end

@interface NSConcreteMapTableObjectEnumerator : NSConcreteMapTableKeyEnumerator
@end

@implementation	NSConcreteMapTable

+ (BOOL)supportsSecureCoding
{
    return YES;
}

+ (void) initialize
{
  if (concreteClass == Nil)
    {
      concreteClass = [NSConcreteMapTable class];
      instanceSize = class_getInstanceSize(concreteClass);
    }
}

- (id) copyWithZone: (NSZone*)aZone
{
  return NSCopyMapTableWithZone(self, aZone);
}

// Entries whose weak object died count until they are reaped, as on macOS.
- (NSUInteger) count
{
  return nodeCount;
}

- (NSUInteger) countByEnumeratingWithState: (NSFastEnumerationState*)state 	
				   objects: (id*)stackbuf
				     count: (NSUInteger)len
{
  state->mutationsPtr = (unsigned long *)&version;
  return GSIMapCountByEnumeratingWithStateObjectsCount
    (self, state, stackbuf, len);
}

- (void) dealloc
{
  GSIMapEmptyMap(self);
  [super dealloc];
}

- (void) encodeWithCoder: (NSCoder*)aCoder
{
  NSPointerFunctionsOptions	keyOptions = legacy ? 0 : self->cb.pf.k.options;
  NSPointerFunctionsOptions	valueOptions = legacy ? 0 : self->cb.pf.v.options;
  int				archivedKeyOptions = (int)keyOptions;
  int				archivedValueOptions = (int)valueOptions;
  int				archivedCount = 0;
  BOOL				weakKeys = NSPointerFunctionsOptionsAreWeak(keyOptions);
  BOOL				weakValues = NSPointerFunctionsOptionsAreWeak(valueOptions);
  GSIMapEnumerator_t		enumerator;
  GSIMapNode			node;

  if (legacy
    || !NSPointerFunctionsOptionsAreArchivable(keyOptions)
    || !NSPointerFunctionsOptionsAreArchivable(valueOptions))
    {
      [NSException raise: NSInvalidArgumentException
		  format: @"NSMapTable has invalid options for encoding"];
    }
  [aCoder encodeValueOfObjCType: "i" at: &archivedKeyOptions];
  [aCoder encodeValueOfObjCType: "i" at: &archivedValueOptions];
  enumerator = GSIMapEnumeratorForMap(self);
  while ((node = GSIMapEnumeratorNextNode(&enumerator)) != 0)
    {
      id	key = GSI_MAP_READ_KEY(self, &node->key).obj;
      id	value = GSI_MAP_READ_VALUE(self, &node->value).obj;

      if (key == nil || value == nil)
	{
	  continue;
	}
      NSPointerFunctionsEncodeMember(aCoder, key, weakKeys);
      NSPointerFunctionsEncodeMember(aCoder, value, weakValues);
      archivedCount++;
    }
  GSIMapEndEnumerator(&enumerator);
  [aCoder encodeObject: nil];
  if ([aCoder allowsKeyedCoding])
    {
      [aCoder encodeInt: archivedCount forKey: @"NS.count"];
    }
}

- (void) finalize
{
  GSIMapEmptyMap(self);
}

- (NSUInteger) hash
{
  return GSI_MAP_ZEROED(self) ? (NSUInteger)self : nodeCount;
}

- (id) init
{
  return [self initWithKeyOptions: 0
		     valueOptions: 0
				  capacity: 0];
}

- (id) initWithCoder: (NSCoder*)aCoder
{
  int		keyOptions = -1;
  int		valueOptions = -1;
  int		count = 0;
  BOOL		keyed = [aCoder allowsKeyedCoding];
  id		key;

  [aCoder decodeValueOfObjCType: "i" at: &keyOptions];
  [aCoder decodeValueOfObjCType: "i" at: &valueOptions];
  if (keyed)
    {
      count = [aCoder decodeIntForKey: @"NS.count"];
    }
  if (count < 0
    || !NSPointerFunctionsOptionsAreArchivable((NSPointerFunctionsOptions)keyOptions)
    || !NSPointerFunctionsOptionsAreArchivable((NSPointerFunctionsOptions)valueOptions))
    {
      [self release];
      return nil;
    }
  self = [self initWithKeyOptions: (NSPointerFunctionsOptions)keyOptions
		     valueOptions: (NSPointerFunctionsOptions)valueOptions
			 capacity: 0];
  if (self == nil)
    {
      return nil;
    }
  if (keyed)
    {
      /* A weak member that was not archived as an object is nil, so the
       * entries are counted rather than read up to a nil.
       */
      int	index;

      /* The options are $0 and $1, the entries follow as pairs. */
      for (index = 0; index < count && NSPointerFunctionsArchiveHasValue(aCoder, 2 + 2 * index); index++)
	{
	  id	value;

	  key = [aCoder decodeObject];
	  value = [aCoder decodeObject];
	  if (key != nil && value != nil)
	    {
	      [self setObject: value forKey: key];
	    }
	}
      return self;
    }
  /* Entries whose key or value is weak could not have been restored. */
  if (NSPointerFunctionsOptionsAreWeak((NSPointerFunctionsOptions)keyOptions)
    || NSPointerFunctionsOptionsAreWeak((NSPointerFunctionsOptions)valueOptions))
    {
      return self;
    }
  while ((key = [aCoder decodeObject]) != nil)
    {
      id	value = [aCoder decodeObject];

      if (value != nil)
	{
	  [self setObject: value forKey: key];
	}
    }
  return self;
}

- (id) initWithKeyPointerFunctions: (NSPointerFunctions*)keyFunctions
	     valuePointerFunctions: (NSPointerFunctions*)valueFunctions
			  capacity: (NSUInteger)initialCapacity
{
  legacy = NO;

  if (!keyFunctions || !valueFunctions) {
    [NSException raise: NSInvalidArgumentException format: @"%@ requires key and value functions", NSStringFromSelector(_cmd)];
  }

  self->cb.pf.k.acquireFunction = keyFunctions.acquireFunction;
  self->cb.pf.k.descriptionFunction = keyFunctions.descriptionFunction;
  self->cb.pf.k.isEqualFunction = keyFunctions.isEqualFunction;
  self->cb.pf.k.relinquishFunction = keyFunctions.relinquishFunction;
  self->cb.pf.k.sizeFunction = keyFunctions.sizeFunction;
  self->cb.pf.k.hashFunction = keyFunctions.hashFunction;
  self->cb.pf.k.options = ((NSConcretePointerFunctions *)keyFunctions)->_options;

  self->cb.pf.v.acquireFunction = valueFunctions.acquireFunction;
  self->cb.pf.v.descriptionFunction = valueFunctions.descriptionFunction;
  self->cb.pf.v.isEqualFunction = valueFunctions.isEqualFunction;
  self->cb.pf.v.relinquishFunction = valueFunctions.relinquishFunction;
  self->cb.pf.v.sizeFunction = valueFunctions.sizeFunction;
  self->cb.pf.v.hashFunction = valueFunctions.hashFunction;
  self->cb.pf.v.options = ((NSConcretePointerFunctions *)valueFunctions)->_options;

#if	GC_WITH_GC
  if (self->cb.pf.k.usesWeakReadAndWriteBarriers)
    {
      if (self->cb.pf.v.usesWeakReadAndWriteBarriers)
	{
	  zone = (NSZone*)nodeWW;
	}
      else
	{
	  zone = (NSZone*)nodeWS;
	}
    }
  else
    {
      if (self->cb.pf.v.usesWeakReadAndWriteBarriers)
	{
	  zone = (NSZone*)nodeSW;
	}
      else
	{
	  zone = (NSZone*)nodeSS;
	}
    }
#endif
  GSIMapInitWithZoneAndCapacity(self, zone, initialCapacity);
  return self;
}

- (NSEnumerator*) keyEnumerator
{
  NSEnumerator	*e;

  e = [[NSConcreteMapTableKeyEnumerator alloc] initWithMapTable: self];
  return [e autorelease];
}

- (NSPointerFunctions*) keyPointerFunctions
{
  NSPointerFunctions	*p = [[NSPointerFunctions alloc] initWithOptions: self->cb.pf.k.options];

  p.acquireFunction = self->cb.pf.k.acquireFunction;
  p.descriptionFunction = self->cb.pf.k.descriptionFunction;
  p.isEqualFunction = self->cb.pf.k.isEqualFunction;
  p.relinquishFunction = self->cb.pf.k.relinquishFunction;
  p.sizeFunction = self->cb.pf.k.sizeFunction;
  p.hashFunction = self->cb.pf.k.hashFunction;
  return [p autorelease];
}

- (NSEnumerator*) objectEnumerator
{
  NSEnumerator	*e;

  e = [[NSConcreteMapTableObjectEnumerator alloc] initWithMapTable: self];
  return [e autorelease];
}

- (id) objectForKey: (id)aKey
{
  if (aKey != nil)
    {
      GSIMapNode	node  = GSIMapNodeForKey(self, (GSIMapKey)aKey);

      if (node)
	{
	  return GSI_MAP_READ_VALUE(self, &node->value).obj;
	}
    }
  return nil;
}

- (void) removeAllObjects
{
  if (nodeCount > 0)
    {
      GSIMapEmptyMap(self);
      version++;
    }
}

- (void) removeObjectForKey: (id)aKey
{
  if (aKey == nil)
    {
      NSWarnMLog(@"attempt to remove nil key from map table %@", self);
      return;
    }
  if (nodeCount > 0)
    {
      GSIMapTable	map = (GSIMapTable)self;
      GSIMapBucket	bucket;
      GSIMapNode	node;

      bucket = GSIMapBucketForKey(map, (GSIMapKey)aKey);
      node = GSIMapStoredNodeForKeyInBucket(map, bucket, (GSIMapKey)aKey);
      if (node != 0)
	{
	  GSIMapRemoveNodeFromMap(map, bucket, node);
	  GSIMapFreeNode(map, node);
	  version++;
	}
    }
}

- (void) setObject: (id)anObject forKey: (id)aKey
{
  GSIMapNode	node;

  // A nil key or a nil object is ignored without raising, and does not remove an existing entry.
  if (aKey == nil || anObject == nil)
    {
      return;
    }
  node = GSIMapNodeForKey(self, (GSIMapKey)aKey);
  if (node)
    {
      if (node->value.obj != anObject)
	{
	  replaceNodeValue(self, node, (GSIMapVal)anObject);
	  version++;
	}
    }
  else
    {
      GSIMapAddPair(self, (GSIMapKey)aKey, (GSIMapVal)anObject);
      version++;
    }
}

- (NSPointerFunctions*) valuePointerFunctions
{
  NSPointerFunctions	*p = [[NSPointerFunctions alloc] initWithOptions: self->cb.pf.v.options];

  p.acquireFunction = self->cb.pf.v.acquireFunction;
  p.descriptionFunction = self->cb.pf.v.descriptionFunction;
  p.isEqualFunction = self->cb.pf.v.isEqualFunction;
  p.relinquishFunction = self->cb.pf.v.relinquishFunction;
  p.sizeFunction = self->cb.pf.v.sizeFunction;
  p.hashFunction = self->cb.pf.v.hashFunction;
  return [p autorelease];
}

- (NSUInteger) sizeInBytesExcluding: (NSHashTable*)exclude
{
  NSUInteger	size = [super sizeInBytesExcluding: exclude];

  if (size > 0)
    {
/* If we knew that this table held objects, we could return their size...
 *
 *    GSIMapEnumerator_t	enumerator = GSIMapEnumeratorForMap(self);
 *    GSIMapNode 		node = GSIMapEnumeratorNextNode(&enumerator);
 *
 *    while (node != 0)
 *      {
 *        node = GSIMapEnumeratorNextNode(&enumerator);
 *        size += [node->key.obj sizeInBytesExcluding: exclude];
 *        size += [node->value.obj sizeInBytesExcluding: exclude];
 *      }
 *    GSIMapEndEnumerator(&enumerator);
 */
      size += GSIMapSize(self) - instanceSize;
    }
  return size;
}
@end

@implementation NSConcreteMapTableKeyEnumerator

- (id) initWithMapTable: (NSConcreteMapTable*)t
{
  table = RETAIN(t);
  enumerator = GSIMapEnumeratorForMap(table);
  return self;
}

- (id) nextObject
{
  GSIMapNode	node;

  while ((node = GSIMapEnumeratorNextNode(&enumerator)) != 0)
    {
      id	key = GSI_MAP_READ_KEY(table, &node->key).obj;

      if (key != nil)
	{
	  return key;
	}
    }
  return nil;
}

- (void) dealloc
{
  GSIMapEndEnumerator(&enumerator);
  RELEASE(table);
  [super dealloc];
}

@end

@implementation NSConcreteMapTableObjectEnumerator

- (id) nextObject
{
  GSIMapNode	node;

  while ((node = GSIMapEnumeratorNextNode(&enumerator)) != 0)
    {
      id	val = GSI_MAP_READ_VALUE(table, &node->value).obj;

      if (val != nil)
	{
	  return val;
	}
    }
  return nil;
}

@end

