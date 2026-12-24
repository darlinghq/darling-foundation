/* A Bison parser, made by GNU Bison 3.8.2.  */

/* Bison implementation for Yacc-like parsers in C

   Copyright (C) 1984, 1989-1990, 2000-2015, 2018-2021 Free Software Foundation,
   Inc.

   This program is free software: you can redistribute it and/or modify
   it under the terms of the GNU General Public License as published by
   the Free Software Foundation, either version 3 of the License, or
   (at your option) any later version.

   This program is distributed in the hope that it will be useful,
   but WITHOUT ANY WARRANTY; without even the implied warranty of
   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
   GNU General Public License for more details.

   You should have received a copy of the GNU General Public License
   along with this program.  If not, see <https://www.gnu.org/licenses/>.  */

/* As a special exception, you may create a larger work that contains
   part or all of the Bison parser skeleton and distribute that work
   under terms of your choice, so long as that work isn't itself a
   parser generator using the skeleton or a modified version thereof
   as a parser skeleton.  Alternatively, if you modify or redistribute
   the parser skeleton itself, you may (at your option) remove this
   special exception, which will cause the skeleton and the resulting
   Bison output files to be licensed under the GNU General Public
   License without this special exception.

   This special exception was added by the Free Software Foundation in
   version 2.2 of Bison.  */

/* C LALR(1) parser skeleton written by Richard Stallman, by
   simplifying the original so-called "semantic" parser.  */

/* DO NOT RELY ON FEATURES THAT ARE NOT DOCUMENTED in the manual,
   especially those whose name start with YY_ or yy_.  They are
   private implementation details that can be changed or removed.  */

/* All symbols defined below should begin with yy or YY, to avoid
   infringing on user name space.  This should be done even for local
   variables, as they might otherwise be expanded by user macros.
   There are some unavoidable exceptions within include files to
   define necessary library symbols; they are noted "INFRINGES ON
   USER NAME SPACE" below.  */

/* Identify Bison output, and Bison version.  */
#define YYBISON 30802

/* Bison version string.  */
#define YYBISON_VERSION "3.8.2"

/* Skeleton name.  */
#define YYSKELETON_NAME "yacc.c"

/* Pure parsers.  */
#define YYPURE 1

/* Push parsers.  */
#define YYPUSH 0

/* Pull parsers.  */
#define YYPULL 1


/* Substitute the variable and function names.  */
#define yyparse         predicate_parse
#define yylex           predicate_lex
#define yyerror         predicate_error
#define yydebug         predicate_debug
#define yynerrs         predicate_nerrs

/* First part of user prologue.  */
#line 1 "NSPredicateParser.ym"

    #import <Foundation/NSPredicate.h>
    #import <Foundation/NSCompoundPredicate.h>
    #import <Foundation/NSComparisonPredicate.h>
    #import <Foundation/NSExpression.h>
    #import <Foundation/NSNull.h>
    #import "NSPredicateInternal.h"
    #import "NSPredicateOperator.h"
    #import "NSExpressionInternal.h"

    #import "NSPredicateParser.tab.h"
    #import "NSPredicateLexer.h"

#if !__BLOCKS__
#define args(formatType) ((args)->function((args)->context, (formatType)))
#endif

    CF_PRIVATE int predicate_parse(yyscan_t lexer, argBlock args, NSPredicate **predicate);

    extern void _predicate_lexer_create(const char *string, yyscan_t *lexer, YY_BUFFER_STATE *state);
    extern void _predicate_lexer_destroy(yyscan_t lexer, YY_BUFFER_STATE state);

    static void predicate_error(yyscan_t scanner, argBlock args, NSPredicate **predicate, const char *error);

    static NSTruePredicate *truePredicate;
    static NSFalsePredicate *falsePredicate;

    static NSConstantValueExpression *zeroExpression;
    static NSConstantValueExpression *nullExpression;
    static NSConstantValueExpression *yesExpression;
    static NSConstantValueExpression *noExpression;

    static NSSymbolicExpression *firstExpression;
    static NSSymbolicExpression *lastExpression;
    static NSSymbolicExpression *sizeExpression;

    static NSSelfExpression *selfExpression;

    static SEL add_to_;
    static SEL from_subtract_;
    static SEL multiply_by_;
    static SEL divide_by_;
    static SEL raise_toPower_;
    static SEL objectFrom_withIndex_;

    static NSFunctionExpression *binaryFunc(SEL selector, NSExpression *lhs, NSExpression *rhs);
    static NSExpression *concatKeypathExpressions(NSExpression *lhs, NSExpression *rhs);
    static SEL selectorFromIdentifier(NSString *name, NSUInteger argumentCount);
    static NSExpression *coerceObjectToExpression(argBlock args, NSString *formatType);
    static NSComparisonPredicateOptions parseComparisonOptions(NSString *optionString);
    static NSPredicate *comparisonPredicate(NSExpression *lhs, NSExpression *rhs, NSComparisonPredicateModifier modifier, NSPredicateOperatorType type, NSComparisonPredicateOptions options, SEL customSelector);

    @interface NSComparisonPredicate (Internal)
    + (NSPredicate *)predicateWithPredicateOperator:(NSPredicateOperator *)predicateOperator leftExpression:(NSExpression *)lhs rightExpression:(NSExpression *)rhs;
    @end

    #pragma clang diagnostic push
    #pragma clang diagnostic ignored "-Wunreachable-code"

#line 136 "NSPredicateParser.tab.c"

# ifndef YY_CAST
#  ifdef __cplusplus
#   define YY_CAST(Type, Val) static_cast<Type> (Val)
#   define YY_REINTERPRET_CAST(Type, Val) reinterpret_cast<Type> (Val)
#  else
#   define YY_CAST(Type, Val) ((Type) (Val))
#   define YY_REINTERPRET_CAST(Type, Val) ((Type) (Val))
#  endif
# endif
# ifndef YY_NULLPTR
#  if defined __cplusplus
#   if 201103L <= __cplusplus
#    define YY_NULLPTR nullptr
#   else
#    define YY_NULLPTR 0
#   endif
#  else
#   define YY_NULLPTR ((void*)0)
#  endif
# endif

#include "NSPredicateParser.tab.h"
/* Symbol kind.  */
enum yysymbol_kind_t
{
  YYSYMBOL_YYEMPTY = -2,
  YYSYMBOL_YYEOF = 0,                      /* "end of file"  */
  YYSYMBOL_YYerror = 1,                    /* error  */
  YYSYMBOL_YYUNDEF = 2,                    /* "invalid token"  */
  YYSYMBOL_LPAREN = 3,                     /* LPAREN  */
  YYSYMBOL_RPAREN = 4,                     /* RPAREN  */
  YYSYMBOL_LCURLY = 5,                     /* LCURLY  */
  YYSYMBOL_RCURLY = 6,                     /* RCURLY  */
  YYSYMBOL_LSQUARE = 7,                    /* LSQUARE  */
  YYSYMBOL_RSQUARE = 8,                    /* RSQUARE  */
  YYSYMBOL_EQUAL = 9,                      /* EQUAL  */
  YYSYMBOL_NOT_EQUAL = 10,                 /* NOT_EQUAL  */
  YYSYMBOL_LESS_THAN = 11,                 /* LESS_THAN  */
  YYSYMBOL_GREATER_THAN = 12,              /* GREATER_THAN  */
  YYSYMBOL_LESS_THAN_OR_EQUAL = 13,        /* LESS_THAN_OR_EQUAL  */
  YYSYMBOL_GREATER_THAN_OR_EQUAL = 14,     /* GREATER_THAN_OR_EQUAL  */
  YYSYMBOL_AND = 15,                       /* AND  */
  YYSYMBOL_OR = 16,                        /* OR  */
  YYSYMBOL_NOT = 17,                       /* NOT  */
  YYSYMBOL_PERIOD = 18,                    /* PERIOD  */
  YYSYMBOL_PLUS = 19,                      /* PLUS  */
  YYSYMBOL_MINUS = 20,                     /* MINUS  */
  YYSYMBOL_TIMES = 21,                     /* TIMES  */
  YYSYMBOL_DIVIDE = 22,                    /* DIVIDE  */
  YYSYMBOL_POWER = 23,                     /* POWER  */
  YYSYMBOL_ASSIGN = 24,                    /* ASSIGN  */
  YYSYMBOL_COMMA = 25,                     /* COMMA  */
  YYSYMBOL_DOLLAR = 26,                    /* DOLLAR  */
  YYSYMBOL_PERCENT = 27,                   /* PERCENT  */
  YYSYMBOL_BETWEEN = 28,                   /* BETWEEN  */
  YYSYMBOL_CONTAINS = 29,                  /* CONTAINS  */
  YYSYMBOL_IN = 30,                        /* IN  */
  YYSYMBOL_BEGINS_WITH = 31,               /* BEGINS_WITH  */
  YYSYMBOL_ENDS_WITH = 32,                 /* ENDS_WITH  */
  YYSYMBOL_LIKE = 33,                      /* LIKE  */
  YYSYMBOL_MATCHES = 34,                   /* MATCHES  */
  YYSYMBOL_ANY = 35,                       /* ANY  */
  YYSYMBOL_ALL = 36,                       /* ALL  */
  YYSYMBOL_NONE = 37,                      /* NONE  */
  YYSYMBOL_SOME = 38,                      /* SOME  */
  YYSYMBOL_TRUE_PREDICATE = 39,            /* TRUE_PREDICATE  */
  YYSYMBOL_FALSE_PREDICATE = 40,           /* FALSE_PREDICATE  */
  YYSYMBOL_NULL_TOK = 41,                  /* NULL_TOK  */
  YYSYMBOL_TRUE_TOK = 42,                  /* TRUE_TOK  */
  YYSYMBOL_FALSE_TOK = 43,                 /* FALSE_TOK  */
  YYSYMBOL_SELF = 44,                      /* SELF  */
  YYSYMBOL_SUBQUERY = 45,                  /* SUBQUERY  */
  YYSYMBOL_FIRST = 46,                     /* FIRST  */
  YYSYMBOL_LAST = 47,                      /* LAST  */
  YYSYMBOL_SIZE = 48,                      /* SIZE  */
  YYSYMBOL_AT = 49,                        /* AT  */
  YYSYMBOL_NUMBER = 50,                    /* NUMBER  */
  YYSYMBOL_STRING = 51,                    /* STRING  */
  YYSYMBOL_IDENTIFIER = 52,                /* IDENTIFIER  */
  YYSYMBOL_CUSTOM_SELECTOR = 53,           /* CUSTOM_SELECTOR  */
  YYSYMBOL_YYACCEPT = 54,                  /* $accept  */
  YYSYMBOL_Start = 55,                     /* Start  */
  YYSYMBOL_Predicate = 56,                 /* Predicate  */
  YYSYMBOL_CompoundPredicate = 57,         /* CompoundPredicate  */
  YYSYMBOL_ComparisonPredicate = 58,       /* ComparisonPredicate  */
  YYSYMBOL_UnqualifiedComparisonPredicate = 59, /* UnqualifiedComparisonPredicate  */
  YYSYMBOL_Operator = 60,                  /* Operator  */
  YYSYMBOL_OperatorWithOptions = 61,       /* OperatorWithOptions  */
  YYSYMBOL_OperatorType = 62,              /* OperatorType  */
  YYSYMBOL_Expression = 63,                /* Expression  */
  YYSYMBOL_BinaryExpression = 64,          /* BinaryExpression  */
  YYSYMBOL_Index = 65,                     /* Index  */
  YYSYMBOL_KeypathExpression = 66,         /* KeypathExpression  */
  YYSYMBOL_ValueExpression = 67,           /* ValueExpression  */
  YYSYMBOL_ExpressionList = 68,            /* ExpressionList  */
  YYSYMBOL_Format = 69,                    /* Format  */
  YYSYMBOL_Variable = 70                   /* Variable  */
};
typedef enum yysymbol_kind_t yysymbol_kind_t;




#ifdef short
# undef short
#endif

/* On compilers that do not define __PTRDIFF_MAX__ etc., make sure
   <limits.h> and (if available) <stdint.h> are included
   so that the code can choose integer types of a good width.  */

#ifndef __PTRDIFF_MAX__
# include <limits.h> /* INFRINGES ON USER NAME SPACE */
# if defined __STDC_VERSION__ && 199901 <= __STDC_VERSION__
#  include <stdint.h> /* INFRINGES ON USER NAME SPACE */
#  define YY_STDINT_H
# endif
#endif

/* Narrow types that promote to a signed type and that can represent a
   signed or unsigned integer of at least N bits.  In tables they can
   save space and decrease cache pressure.  Promoting to a signed type
   helps avoid bugs in integer arithmetic.  */

#ifdef __INT_LEAST8_MAX__
typedef __INT_LEAST8_TYPE__ yytype_int8;
#elif defined YY_STDINT_H
typedef int_least8_t yytype_int8;
#else
typedef signed char yytype_int8;
#endif

#ifdef __INT_LEAST16_MAX__
typedef __INT_LEAST16_TYPE__ yytype_int16;
#elif defined YY_STDINT_H
typedef int_least16_t yytype_int16;
#else
typedef short yytype_int16;
#endif

/* Work around bug in HP-UX 11.23, which defines these macros
   incorrectly for preprocessor constants.  This workaround can likely
   be removed in 2023, as HPE has promised support for HP-UX 11.23
   (aka HP-UX 11i v2) only through the end of 2022; see Table 2 of
   <https://h20195.www2.hpe.com/V2/getpdf.aspx/4AA4-7673ENW.pdf>.  */
#ifdef __hpux
# undef UINT_LEAST8_MAX
# undef UINT_LEAST16_MAX
# define UINT_LEAST8_MAX 255
# define UINT_LEAST16_MAX 65535
#endif

#if defined __UINT_LEAST8_MAX__ && __UINT_LEAST8_MAX__ <= __INT_MAX__
typedef __UINT_LEAST8_TYPE__ yytype_uint8;
#elif (!defined __UINT_LEAST8_MAX__ && defined YY_STDINT_H \
       && UINT_LEAST8_MAX <= INT_MAX)
typedef uint_least8_t yytype_uint8;
#elif !defined __UINT_LEAST8_MAX__ && UCHAR_MAX <= INT_MAX
typedef unsigned char yytype_uint8;
#else
typedef short yytype_uint8;
#endif

#if defined __UINT_LEAST16_MAX__ && __UINT_LEAST16_MAX__ <= __INT_MAX__
typedef __UINT_LEAST16_TYPE__ yytype_uint16;
#elif (!defined __UINT_LEAST16_MAX__ && defined YY_STDINT_H \
       && UINT_LEAST16_MAX <= INT_MAX)
typedef uint_least16_t yytype_uint16;
#elif !defined __UINT_LEAST16_MAX__ && USHRT_MAX <= INT_MAX
typedef unsigned short yytype_uint16;
#else
typedef int yytype_uint16;
#endif

#ifndef YYPTRDIFF_T
# if defined __PTRDIFF_TYPE__ && defined __PTRDIFF_MAX__
#  define YYPTRDIFF_T __PTRDIFF_TYPE__
#  define YYPTRDIFF_MAXIMUM __PTRDIFF_MAX__
# elif defined PTRDIFF_MAX
#  ifndef ptrdiff_t
#   include <stddef.h> /* INFRINGES ON USER NAME SPACE */
#  endif
#  define YYPTRDIFF_T ptrdiff_t
#  define YYPTRDIFF_MAXIMUM PTRDIFF_MAX
# else
#  define YYPTRDIFF_T long
#  define YYPTRDIFF_MAXIMUM LONG_MAX
# endif
#endif

#ifndef YYSIZE_T
# ifdef __SIZE_TYPE__
#  define YYSIZE_T __SIZE_TYPE__
# elif defined size_t
#  define YYSIZE_T size_t
# elif defined __STDC_VERSION__ && 199901 <= __STDC_VERSION__
#  include <stddef.h> /* INFRINGES ON USER NAME SPACE */
#  define YYSIZE_T size_t
# else
#  define YYSIZE_T unsigned
# endif
#endif

#define YYSIZE_MAXIMUM                                  \
  YY_CAST (YYPTRDIFF_T,                                 \
           (YYPTRDIFF_MAXIMUM < YY_CAST (YYSIZE_T, -1)  \
            ? YYPTRDIFF_MAXIMUM                         \
            : YY_CAST (YYSIZE_T, -1)))

#define YYSIZEOF(X) YY_CAST (YYPTRDIFF_T, sizeof (X))


/* Stored state numbers (used for stacks). */
typedef yytype_int8 yy_state_t;

/* State numbers in computations.  */
typedef int yy_state_fast_t;

#ifndef YY_
# if defined YYENABLE_NLS && YYENABLE_NLS
#  if ENABLE_NLS
#   include <libintl.h> /* INFRINGES ON USER NAME SPACE */
#   define YY_(Msgid) dgettext ("bison-runtime", Msgid)
#  endif
# endif
# ifndef YY_
#  define YY_(Msgid) Msgid
# endif
#endif


#ifndef YY_ATTRIBUTE_PURE
# if defined __GNUC__ && 2 < __GNUC__ + (96 <= __GNUC_MINOR__)
#  define YY_ATTRIBUTE_PURE __attribute__ ((__pure__))
# else
#  define YY_ATTRIBUTE_PURE
# endif
#endif

#ifndef YY_ATTRIBUTE_UNUSED
# if defined __GNUC__ && 2 < __GNUC__ + (7 <= __GNUC_MINOR__)
#  define YY_ATTRIBUTE_UNUSED __attribute__ ((__unused__))
# else
#  define YY_ATTRIBUTE_UNUSED
# endif
#endif

/* Suppress unused-variable warnings by "using" E.  */
#if ! defined lint || defined __GNUC__
# define YY_USE(E) ((void) (E))
#else
# define YY_USE(E) /* empty */
#endif

/* Suppress an incorrect diagnostic about yylval being uninitialized.  */
#if defined __GNUC__ && ! defined __ICC && 406 <= __GNUC__ * 100 + __GNUC_MINOR__
# if __GNUC__ * 100 + __GNUC_MINOR__ < 407
#  define YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN                           \
    _Pragma ("GCC diagnostic push")                                     \
    _Pragma ("GCC diagnostic ignored \"-Wuninitialized\"")
# else
#  define YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN                           \
    _Pragma ("GCC diagnostic push")                                     \
    _Pragma ("GCC diagnostic ignored \"-Wuninitialized\"")              \
    _Pragma ("GCC diagnostic ignored \"-Wmaybe-uninitialized\"")
# endif
# define YY_IGNORE_MAYBE_UNINITIALIZED_END      \
    _Pragma ("GCC diagnostic pop")
#else
# define YY_INITIAL_VALUE(Value) Value
#endif
#ifndef YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
# define YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
# define YY_IGNORE_MAYBE_UNINITIALIZED_END
#endif
#ifndef YY_INITIAL_VALUE
# define YY_INITIAL_VALUE(Value) /* Nothing. */
#endif

#if defined __cplusplus && defined __GNUC__ && ! defined __ICC && 6 <= __GNUC__
# define YY_IGNORE_USELESS_CAST_BEGIN                          \
    _Pragma ("GCC diagnostic push")                            \
    _Pragma ("GCC diagnostic ignored \"-Wuseless-cast\"")
# define YY_IGNORE_USELESS_CAST_END            \
    _Pragma ("GCC diagnostic pop")
#endif
#ifndef YY_IGNORE_USELESS_CAST_BEGIN
# define YY_IGNORE_USELESS_CAST_BEGIN
# define YY_IGNORE_USELESS_CAST_END
#endif


#define YY_ASSERT(E) ((void) (0 && (E)))

#if !defined yyoverflow

/* The parser invokes alloca or malloc; define the necessary symbols.  */

# ifdef YYSTACK_USE_ALLOCA
#  if YYSTACK_USE_ALLOCA
#   ifdef __GNUC__
#    define YYSTACK_ALLOC __builtin_alloca
#   elif defined __BUILTIN_VA_ARG_INCR
#    include <alloca.h> /* INFRINGES ON USER NAME SPACE */
#   elif defined _AIX
#    define YYSTACK_ALLOC __alloca
#   elif defined _MSC_VER
#    include <malloc.h> /* INFRINGES ON USER NAME SPACE */
#    define alloca _alloca
#   else
#    define YYSTACK_ALLOC alloca
#    if ! defined _ALLOCA_H && ! defined EXIT_SUCCESS
#     include <stdlib.h> /* INFRINGES ON USER NAME SPACE */
      /* Use EXIT_SUCCESS as a witness for stdlib.h.  */
#     ifndef EXIT_SUCCESS
#      define EXIT_SUCCESS 0
#     endif
#    endif
#   endif
#  endif
# endif

# ifdef YYSTACK_ALLOC
   /* Pacify GCC's 'empty if-body' warning.  */
#  define YYSTACK_FREE(Ptr) do { /* empty */; } while (0)
#  ifndef YYSTACK_ALLOC_MAXIMUM
    /* The OS might guarantee only one guard page at the bottom of the stack,
       and a page size can be as small as 4096 bytes.  So we cannot safely
       invoke alloca (N) if N exceeds 4096.  Use a slightly smaller number
       to allow for a few compiler-allocated temporary stack slots.  */
#   define YYSTACK_ALLOC_MAXIMUM 4032 /* reasonable circa 2006 */
#  endif
# else
#  define YYSTACK_ALLOC YYMALLOC
#  define YYSTACK_FREE YYFREE
#  ifndef YYSTACK_ALLOC_MAXIMUM
#   define YYSTACK_ALLOC_MAXIMUM YYSIZE_MAXIMUM
#  endif
#  if (defined __cplusplus && ! defined EXIT_SUCCESS \
       && ! ((defined YYMALLOC || defined malloc) \
             && (defined YYFREE || defined free)))
#   include <stdlib.h> /* INFRINGES ON USER NAME SPACE */
#   ifndef EXIT_SUCCESS
#    define EXIT_SUCCESS 0
#   endif
#  endif
#  ifndef YYMALLOC
#   define YYMALLOC malloc
#   if ! defined malloc && ! defined EXIT_SUCCESS
void *malloc (YYSIZE_T); /* INFRINGES ON USER NAME SPACE */
#   endif
#  endif
#  ifndef YYFREE
#   define YYFREE free
#   if ! defined free && ! defined EXIT_SUCCESS
void free (void *); /* INFRINGES ON USER NAME SPACE */
#   endif
#  endif
# endif
#endif /* !defined yyoverflow */

#if (! defined yyoverflow \
     && (! defined __cplusplus \
         || (defined YYSTYPE_IS_TRIVIAL && YYSTYPE_IS_TRIVIAL)))

/* A type that is properly aligned for any stack member.  */
union yyalloc
{
  yy_state_t yyss_alloc;
  YYSTYPE yyvs_alloc;
};

/* The size of the maximum gap between one aligned stack and the next.  */
# define YYSTACK_GAP_MAXIMUM (YYSIZEOF (union yyalloc) - 1)

/* The size of an array large to enough to hold all stacks, each with
   N elements.  */
# define YYSTACK_BYTES(N) \
     ((N) * (YYSIZEOF (yy_state_t) + YYSIZEOF (YYSTYPE)) \
      + YYSTACK_GAP_MAXIMUM)

# define YYCOPY_NEEDED 1

/* Relocate STACK from its old location to the new one.  The
   local variables YYSIZE and YYSTACKSIZE give the old and new number of
   elements in the stack, and YYPTR gives the new location of the
   stack.  Advance YYPTR to a properly aligned location for the next
   stack.  */
# define YYSTACK_RELOCATE(Stack_alloc, Stack)                           \
    do                                                                  \
      {                                                                 \
        YYPTRDIFF_T yynewbytes;                                         \
        YYCOPY (&yyptr->Stack_alloc, Stack, yysize);                    \
        Stack = &yyptr->Stack_alloc;                                    \
        yynewbytes = yystacksize * YYSIZEOF (*Stack) + YYSTACK_GAP_MAXIMUM; \
        yyptr += yynewbytes / YYSIZEOF (*yyptr);                        \
      }                                                                 \
    while (0)

#endif

#if defined YYCOPY_NEEDED && YYCOPY_NEEDED
/* Copy COUNT objects from SRC to DST.  The source and destination do
   not overlap.  */
# ifndef YYCOPY
#  if defined __GNUC__ && 1 < __GNUC__
#   define YYCOPY(Dst, Src, Count) \
      __builtin_memcpy (Dst, Src, YY_CAST (YYSIZE_T, (Count)) * sizeof (*(Src)))
#  else
#   define YYCOPY(Dst, Src, Count)              \
      do                                        \
        {                                       \
          YYPTRDIFF_T yyi;                      \
          for (yyi = 0; yyi < (Count); yyi++)   \
            (Dst)[yyi] = (Src)[yyi];            \
        }                                       \
      while (0)
#  endif
# endif
#endif /* !YYCOPY_NEEDED */

/* YYFINAL -- State number of the termination state.  */
#define YYFINAL  51
/* YYLAST -- Last index in YYTABLE.  */
#define YYLAST   271

/* YYNTOKENS -- Number of terminals.  */
#define YYNTOKENS  54
/* YYNNTS -- Number of nonterminals.  */
#define YYNNTS  17
/* YYNRULES -- Number of rules.  */
#define YYNRULES  70
/* YYNSTATES -- Number of states.  */
#define YYNSTATES  113

/* YYMAXUTOK -- Last valid token kind.  */
#define YYMAXUTOK   308


/* YYTRANSLATE(TOKEN-NUM) -- Symbol number corresponding to TOKEN-NUM
   as returned by yylex, with out-of-bounds checking.  */
#define YYTRANSLATE(YYX)                                \
  (0 <= (YYX) && (YYX) <= YYMAXUTOK                     \
   ? YY_CAST (yysymbol_kind_t, yytranslate[YYX])        \
   : YYSYMBOL_YYUNDEF)

/* YYTRANSLATE[TOKEN-NUM] -- Symbol number corresponding to TOKEN-NUM
   as returned by yylex.  */
static const yytype_int8 yytranslate[] =
{
       0,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     2,     2,     2,     2,
       2,     2,     2,     2,     2,     2,     1,     2,     3,     4,
       5,     6,     7,     8,     9,    10,    11,    12,    13,    14,
      15,    16,    17,    18,    19,    20,    21,    22,    23,    24,
      25,    26,    27,    28,    29,    30,    31,    32,    33,    34,
      35,    36,    37,    38,    39,    40,    41,    42,    43,    44,
      45,    46,    47,    48,    49,    50,    51,    52,    53
};

#if YYDEBUG
/* YYRLINE[YYN] -- Source line where rule number YYN was defined.  */
static const yytype_int16 yyrline[] =
{
       0,   209,   209,   212,   213,   214,   215,   216,   219,   220,
     221,   224,   225,   226,   227,   228,   231,   234,   235,   236,
     239,   240,   243,   244,   245,   246,   247,   248,   249,   250,
     251,   252,   253,   254,   257,   258,   259,   260,   261,   262,
     263,   264,   267,   268,   269,   270,   271,   272,   273,   276,
     277,   278,   279,   282,   283,   284,   287,   288,   289,   290,
     291,   292,   293,   294,   295,   296,   299,   300,   303,   304,
     307
};
#endif

/** Accessing symbol of state STATE.  */
#define YY_ACCESSING_SYMBOL(State) YY_CAST (yysymbol_kind_t, yystos[State])

#if YYDEBUG || 0
/* The user-facing name of the symbol whose (internal) number is
   YYSYMBOL.  No bounds checking.  */
static const char *yysymbol_name (yysymbol_kind_t yysymbol) YY_ATTRIBUTE_UNUSED;

/* YYTNAME[SYMBOL-NUM] -- String name of the symbol SYMBOL-NUM.
   First, the terminals, then, starting at YYNTOKENS, nonterminals.  */
static const char *const yytname[] =
{
  "\"end of file\"", "error", "\"invalid token\"", "LPAREN", "RPAREN",
  "LCURLY", "RCURLY", "LSQUARE", "RSQUARE", "EQUAL", "NOT_EQUAL",
  "LESS_THAN", "GREATER_THAN", "LESS_THAN_OR_EQUAL",
  "GREATER_THAN_OR_EQUAL", "AND", "OR", "NOT", "PERIOD", "PLUS", "MINUS",
  "TIMES", "DIVIDE", "POWER", "ASSIGN", "COMMA", "DOLLAR", "PERCENT",
  "BETWEEN", "CONTAINS", "IN", "BEGINS_WITH", "ENDS_WITH", "LIKE",
  "MATCHES", "ANY", "ALL", "NONE", "SOME", "TRUE_PREDICATE",
  "FALSE_PREDICATE", "NULL_TOK", "TRUE_TOK", "FALSE_TOK", "SELF",
  "SUBQUERY", "FIRST", "LAST", "SIZE", "AT", "NUMBER", "STRING",
  "IDENTIFIER", "CUSTOM_SELECTOR", "$accept", "Start", "Predicate",
  "CompoundPredicate", "ComparisonPredicate",
  "UnqualifiedComparisonPredicate", "Operator", "OperatorWithOptions",
  "OperatorType", "Expression", "BinaryExpression", "Index",
  "KeypathExpression", "ValueExpression", "ExpressionList", "Format",
  "Variable", YY_NULLPTR
};

static const char *
yysymbol_name (yysymbol_kind_t yysymbol)
{
  return yytname[yysymbol];
}
#endif

#define YYPACT_NINF (-52)

#define yypact_value_is_default(Yyn) \
  ((Yyn) == YYPACT_NINF)

#define YYTABLE_NINF (-1)

#define yytable_value_is_error(Yyn) \
  0

/* YYPACT[STATE-NUM] -- Index in YYTABLE of the portion describing
   STATE-NUM.  */
static const yytype_int16 yypact[] =
{
      55,    55,   110,    55,   165,   -51,    13,   165,   165,   165,
     165,   -52,   -52,   -52,   -52,   -52,   -52,    15,   -49,   -52,
     -52,    53,    57,    34,   -52,   -52,   -52,   211,   -52,   -52,
     -52,    37,    12,     1,   165,   -52,   248,    11,   -52,    56,
     -52,   -52,   -52,   -52,   -52,   -52,   -52,   -52,   165,   -52,
     153,   -52,    55,    55,    98,   -52,   -52,   -52,   -52,   -52,
     -52,   165,   165,   165,   165,   165,   165,   -52,   -52,   -52,
     -52,   -52,   -52,   -52,   -52,   165,   -52,    66,   165,   -52,
     -52,   231,   -52,   165,   240,   -52,     0,    47,   -52,   -52,
     -52,   -52,   248,    68,    21,    56,    56,    41,    41,   -52,
     248,    32,   -52,   248,    48,   -52,   -52,    77,    61,   -52,
      55,    22,   -52
};

/* YYDEFACT[STATE-NUM] -- Default reduction number in state STATE-NUM.
   Performed when YYTABLE does not specify something else to do.  Zero
   means the default is an error.  */
static const yytype_int8 yydefact[] =
{
       0,     0,     0,     0,     0,     0,     0,     0,     0,     0,
       0,     5,     6,    60,    61,    62,    63,     0,     0,    57,
      56,    53,     0,     2,     4,     3,    11,     0,    34,    39,
      40,    59,     0,     0,     0,    64,    66,     0,    10,    47,
      70,    68,    69,    58,    12,    14,    15,    13,     0,    54,
       0,     1,     0,     0,     0,    22,    23,    24,    25,    26,
      27,     0,     0,     0,     0,     0,     0,    17,    28,    29,
      30,    31,    32,    33,    19,     0,    18,    20,     0,     7,
      41,     0,    65,     0,     0,    35,     0,     8,     9,    50,
      51,    52,    49,     0,    55,    45,    46,    43,    44,    42,
      16,     0,    38,    67,     0,    36,    48,     0,     0,    21,
       0,     0,    37
};

/* YYPGOTO[NTERM-NUM].  */
static const yytype_int8 yypgoto[] =
{
     -52,   -52,    -1,   -52,   -52,    38,   -52,   -52,   -52,     5,
     -52,   -52,   -52,   -52,    39,   -52,   -17
};

/* YYDEFGOTO[NTERM-NUM].  */
static const yytype_int8 yydefgoto[] =
{
       0,    22,    23,    24,    25,    26,    75,    76,    77,    27,
      28,    93,    29,    30,    37,    43,    31
};

/* YYTABLE[YYPACT[STATE-NUM]] -- What to do in state STATE-NUM.  If
   positive, shift that token.  If negative, reduce the rule whose
   number is the opposite.  If YYTABLE_NINF, syntax error.  */
static const yytype_int8 yytable[] =
{
      32,    40,    38,    49,   105,    80,    33,    36,    54,    39,
      55,    56,    57,    58,    59,    60,    79,    82,    48,    61,
      62,    63,    64,    65,    66,    83,   112,    52,    53,    67,
      68,    69,    70,    71,    72,    73,    83,    52,    53,    81,
      62,    63,    64,    65,    66,    44,    45,    46,    47,    52,
      53,    87,    88,    84,    74,    36,    50,    51,     1,    92,
       2,    78,    41,    53,    66,    42,    94,    95,    96,    97,
      98,    99,     3,   101,     5,     4,   106,    64,    65,    66,
     100,     5,     6,   102,   107,   109,   110,   108,   103,    86,
       7,     8,     9,    10,    11,    12,    13,    14,    15,    16,
      17,    34,     0,     2,    18,    19,    20,    21,     0,   111,
       0,     0,     0,    34,     0,     2,    35,     0,     4,     0,
       0,     0,     0,     0,     5,     6,     0,     0,     0,     0,
       4,     0,     0,     0,     0,     0,     5,     6,     0,    13,
      14,    15,    16,    17,    89,    90,    91,    18,    19,    20,
      21,    13,    14,    15,    16,    17,    34,    85,     2,    18,
      19,    20,    21,     0,     0,     0,     0,     0,    34,     0,
       2,     0,     0,     4,     0,     0,     0,     0,     0,     5,
       6,     0,     0,     0,     0,     4,     0,     0,     0,     0,
       0,     5,     6,     0,    13,    14,    15,    16,    17,     0,
       0,     0,    18,    19,    20,    21,    13,    14,    15,    16,
      17,     0,     0,     0,    18,    19,    20,    21,    54,     0,
      55,    56,    57,    58,    59,    60,     0,     0,     0,    61,
      62,    63,    64,    65,    66,    80,     0,     0,    54,    67,
      68,    69,    70,    71,    72,    73,     0,    54,     0,    61,
      62,    63,    64,    65,    66,    54,     0,     0,    61,    62,
      63,    64,    65,    66,    74,   104,    61,    62,    63,    64,
      65,    66
};

static const yytype_int8 yycheck[] =
{
       1,    52,     3,    52,     4,     4,     1,     2,     7,     4,
       9,    10,    11,    12,    13,    14,     4,     6,     3,    18,
      19,    20,    21,    22,    23,    25,     4,    15,    16,    28,
      29,    30,    31,    32,    33,    34,    25,    15,    16,    34,
      19,    20,    21,    22,    23,     7,     8,     9,    10,    15,
      16,    52,    53,    48,    53,    50,     3,     0,     3,    54,
       5,    24,    49,    16,    23,    52,    61,    62,    63,    64,
      65,    66,    17,     7,    26,    20,     8,    21,    22,    23,
      75,    26,    27,    78,    52,     8,    25,   104,    83,    50,
      35,    36,    37,    38,    39,    40,    41,    42,    43,    44,
      45,     3,    -1,     5,    49,    50,    51,    52,    -1,   110,
      -1,    -1,    -1,     3,    -1,     5,     6,    -1,    20,    -1,
      -1,    -1,    -1,    -1,    26,    27,    -1,    -1,    -1,    -1,
      20,    -1,    -1,    -1,    -1,    -1,    26,    27,    -1,    41,
      42,    43,    44,    45,    46,    47,    48,    49,    50,    51,
      52,    41,    42,    43,    44,    45,     3,     4,     5,    49,
      50,    51,    52,    -1,    -1,    -1,    -1,    -1,     3,    -1,
       5,    -1,    -1,    20,    -1,    -1,    -1,    -1,    -1,    26,
      27,    -1,    -1,    -1,    -1,    20,    -1,    -1,    -1,    -1,
      -1,    26,    27,    -1,    41,    42,    43,    44,    45,    -1,
      -1,    -1,    49,    50,    51,    52,    41,    42,    43,    44,
      45,    -1,    -1,    -1,    49,    50,    51,    52,     7,    -1,
       9,    10,    11,    12,    13,    14,    -1,    -1,    -1,    18,
      19,    20,    21,    22,    23,     4,    -1,    -1,     7,    28,
      29,    30,    31,    32,    33,    34,    -1,     7,    -1,    18,
      19,    20,    21,    22,    23,     7,    -1,    -1,    18,    19,
      20,    21,    22,    23,    53,    25,    18,    19,    20,    21,
      22,    23
};

/* YYSTOS[STATE-NUM] -- The symbol kind of the accessing symbol of
   state STATE-NUM.  */
static const yytype_int8 yystos[] =
{
       0,     3,     5,    17,    20,    26,    27,    35,    36,    37,
      38,    39,    40,    41,    42,    43,    44,    45,    49,    50,
      51,    52,    55,    56,    57,    58,    59,    63,    64,    66,
      67,    70,    56,    63,     3,     6,    63,    68,    56,    63,
      52,    49,    52,    69,    59,    59,    59,    59,     3,    52,
       3,     0,    15,    16,     7,     9,    10,    11,    12,    13,
      14,    18,    19,    20,    21,    22,    23,    28,    29,    30,
      31,    32,    33,    34,    53,    60,    61,    62,    24,     4,
       4,    63,     6,    25,    63,     4,    68,    56,    56,    46,
      47,    48,    63,    65,    63,    63,    63,    63,    63,    63,
      63,     7,    63,    63,    25,     4,     8,    52,    70,     8,
      25,    56,     4
};

/* YYR1[RULE-NUM] -- Symbol kind of the left-hand side of rule RULE-NUM.  */
static const yytype_int8 yyr1[] =
{
       0,    54,    55,    56,    56,    56,    56,    56,    57,    57,
      57,    58,    58,    58,    58,    58,    59,    60,    60,    60,
      61,    61,    62,    62,    62,    62,    62,    62,    62,    62,
      62,    62,    62,    62,    63,    63,    63,    63,    63,    63,
      63,    63,    64,    64,    64,    64,    64,    64,    64,    65,
      65,    65,    65,    66,    66,    66,    67,    67,    67,    67,
      67,    67,    67,    67,    67,    67,    68,    68,    69,    69,
      70
};

/* YYR2[RULE-NUM] -- Number of symbols on the right-hand side of rule RULE-NUM.  */
static const yytype_int8 yyr2[] =
{
       0,     2,     1,     1,     1,     1,     1,     3,     3,     3,
       2,     1,     2,     2,     2,     2,     3,     1,     1,     1,
       1,     4,     1,     1,     1,     1,     1,     1,     1,     1,
       1,     1,     1,     1,     1,     3,     4,     8,     3,     1,
       1,     3,     3,     3,     3,     3,     3,     2,     4,     1,
       1,     1,     1,     1,     2,     3,     1,     1,     2,     1,
       1,     1,     1,     1,     2,     3,     1,     3,     1,     1,
       2
};


enum { YYENOMEM = -2 };

#define yyerrok         (yyerrstatus = 0)
#define yyclearin       (yychar = YYEMPTY)

#define YYACCEPT        goto yyacceptlab
#define YYABORT         goto yyabortlab
#define YYERROR         goto yyerrorlab
#define YYNOMEM         goto yyexhaustedlab


#define YYRECOVERING()  (!!yyerrstatus)

#define YYBACKUP(Token, Value)                                    \
  do                                                              \
    if (yychar == YYEMPTY)                                        \
      {                                                           \
        yychar = (Token);                                         \
        yylval = (Value);                                         \
        YYPOPSTACK (yylen);                                       \
        yystate = *yyssp;                                         \
        goto yybackup;                                            \
      }                                                           \
    else                                                          \
      {                                                           \
        yyerror (scanner, args, predicate, YY_("syntax error: cannot back up")); \
        YYERROR;                                                  \
      }                                                           \
  while (0)

/* Backward compatibility with an undocumented macro.
   Use YYerror or YYUNDEF. */
#define YYERRCODE YYUNDEF


/* Enable debugging if requested.  */
#if YYDEBUG

# ifndef YYFPRINTF
#  include <stdio.h> /* INFRINGES ON USER NAME SPACE */
#  define YYFPRINTF fprintf
# endif

# define YYDPRINTF(Args)                        \
do {                                            \
  if (yydebug)                                  \
    YYFPRINTF Args;                             \
} while (0)




# define YY_SYMBOL_PRINT(Title, Kind, Value, Location)                    \
do {                                                                      \
  if (yydebug)                                                            \
    {                                                                     \
      YYFPRINTF (stderr, "%s ", Title);                                   \
      yy_symbol_print (stderr,                                            \
                  Kind, Value, scanner, args, predicate); \
      YYFPRINTF (stderr, "\n");                                           \
    }                                                                     \
} while (0)


/*-----------------------------------.
| Print this symbol's value on YYO.  |
`-----------------------------------*/

static void
yy_symbol_value_print (FILE *yyo,
                       yysymbol_kind_t yykind, YYSTYPE const * const yyvaluep, yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
  FILE *yyoutput = yyo;
  YY_USE (yyoutput);
  YY_USE (scanner);
  YY_USE (args);
  YY_USE (predicate);
  if (!yyvaluep)
    return;
  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  YY_USE (yykind);
  YY_IGNORE_MAYBE_UNINITIALIZED_END
}


/*---------------------------.
| Print this symbol on YYO.  |
`---------------------------*/

static void
yy_symbol_print (FILE *yyo,
                 yysymbol_kind_t yykind, YYSTYPE const * const yyvaluep, yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
  YYFPRINTF (yyo, "%s %s (",
             yykind < YYNTOKENS ? "token" : "nterm", yysymbol_name (yykind));

  yy_symbol_value_print (yyo, yykind, yyvaluep, scanner, args, predicate);
  YYFPRINTF (yyo, ")");
}

/*------------------------------------------------------------------.
| yy_stack_print -- Print the state stack from its BOTTOM up to its |
| TOP (included).                                                   |
`------------------------------------------------------------------*/

static void
yy_stack_print (yy_state_t *yybottom, yy_state_t *yytop)
{
  YYFPRINTF (stderr, "Stack now");
  for (; yybottom <= yytop; yybottom++)
    {
      int yybot = *yybottom;
      YYFPRINTF (stderr, " %d", yybot);
    }
  YYFPRINTF (stderr, "\n");
}

# define YY_STACK_PRINT(Bottom, Top)                            \
do {                                                            \
  if (yydebug)                                                  \
    yy_stack_print ((Bottom), (Top));                           \
} while (0)


/*------------------------------------------------.
| Report that the YYRULE is going to be reduced.  |
`------------------------------------------------*/

static void
yy_reduce_print (yy_state_t *yyssp, YYSTYPE *yyvsp,
                 int yyrule, yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
  int yylno = yyrline[yyrule];
  int yynrhs = yyr2[yyrule];
  int yyi;
  YYFPRINTF (stderr, "Reducing stack by rule %d (line %d):\n",
             yyrule - 1, yylno);
  /* The symbols being reduced.  */
  for (yyi = 0; yyi < yynrhs; yyi++)
    {
      YYFPRINTF (stderr, "   $%d = ", yyi + 1);
      yy_symbol_print (stderr,
                       YY_ACCESSING_SYMBOL (+yyssp[yyi + 1 - yynrhs]),
                       &yyvsp[(yyi + 1) - (yynrhs)], scanner, args, predicate);
      YYFPRINTF (stderr, "\n");
    }
}

# define YY_REDUCE_PRINT(Rule)          \
do {                                    \
  if (yydebug)                          \
    yy_reduce_print (yyssp, yyvsp, Rule, scanner, args, predicate); \
} while (0)

/* Nonzero means print parse trace.  It is left uninitialized so that
   multiple parsers can coexist.  */
int yydebug;
#else /* !YYDEBUG */
# define YYDPRINTF(Args) ((void) 0)
# define YY_SYMBOL_PRINT(Title, Kind, Value, Location)
# define YY_STACK_PRINT(Bottom, Top)
# define YY_REDUCE_PRINT(Rule)
#endif /* !YYDEBUG */


/* YYINITDEPTH -- initial size of the parser's stacks.  */
#ifndef YYINITDEPTH
# define YYINITDEPTH 200
#endif

/* YYMAXDEPTH -- maximum size the stacks can grow to (effective only
   if the built-in stack extension method is used).

   Do not make this value too large; the results are undefined if
   YYSTACK_ALLOC_MAXIMUM < YYSTACK_BYTES (YYMAXDEPTH)
   evaluated with infinite-precision integer arithmetic.  */

#ifndef YYMAXDEPTH
# define YYMAXDEPTH 10000
#endif






/*-----------------------------------------------.
| Release the memory associated to this symbol.  |
`-----------------------------------------------*/

static void
yydestruct (const char *yymsg,
            yysymbol_kind_t yykind, YYSTYPE *yyvaluep, yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
  YY_USE (yyvaluep);
  YY_USE (scanner);
  YY_USE (args);
  YY_USE (predicate);
  if (!yymsg)
    yymsg = "Deleting";
  YY_SYMBOL_PRINT (yymsg, yykind, yyvaluep, yylocationp);

  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  YY_USE (yykind);
  YY_IGNORE_MAYBE_UNINITIALIZED_END
}






/*----------.
| yyparse.  |
`----------*/

int
yyparse (yyscan_t scanner, argBlock args, NSPredicate **predicate)
{
/* Lookahead token kind.  */
int yychar;


/* The semantic value of the lookahead symbol.  */
/* Default value used for initialization, for pacifying older GCCs
   or non-GCC compilers.  */
YY_INITIAL_VALUE (static YYSTYPE yyval_default;)
YYSTYPE yylval YY_INITIAL_VALUE (= yyval_default);

    /* Number of syntax errors so far.  */
    int yynerrs = 0;

    yy_state_fast_t yystate = 0;
    /* Number of tokens to shift before error messages enabled.  */
    int yyerrstatus = 0;

    /* Refer to the stacks through separate pointers, to allow yyoverflow
       to reallocate them elsewhere.  */

    /* Their size.  */
    YYPTRDIFF_T yystacksize = YYINITDEPTH;

    /* The state stack: array, bottom, top.  */
    yy_state_t yyssa[YYINITDEPTH];
    yy_state_t *yyss = yyssa;
    yy_state_t *yyssp = yyss;

    /* The semantic value stack: array, bottom, top.  */
    YYSTYPE yyvsa[YYINITDEPTH];
    YYSTYPE *yyvs = yyvsa;
    YYSTYPE *yyvsp = yyvs;

  int yyn;
  /* The return value of yyparse.  */
  int yyresult;
  /* Lookahead symbol kind.  */
  yysymbol_kind_t yytoken = YYSYMBOL_YYEMPTY;
  /* The variables used to return semantic value and location from the
     action routines.  */
  YYSTYPE yyval;



#define YYPOPSTACK(N)   (yyvsp -= (N), yyssp -= (N))

  /* The number of symbols on the RHS of the reduced rule.
     Keep to zero when no symbol should be popped.  */
  int yylen = 0;

  YYDPRINTF ((stderr, "Starting parse\n"));

  yychar = YYEMPTY; /* Cause a token to be read.  */

  goto yysetstate;


/*------------------------------------------------------------.
| yynewstate -- push a new state, which is found in yystate.  |
`------------------------------------------------------------*/
yynewstate:
  /* In all cases, when you get here, the value and location stacks
     have just been pushed.  So pushing a state here evens the stacks.  */
  yyssp++;


/*--------------------------------------------------------------------.
| yysetstate -- set current state (the top of the stack) to yystate.  |
`--------------------------------------------------------------------*/
yysetstate:
  YYDPRINTF ((stderr, "Entering state %d\n", yystate));
  YY_ASSERT (0 <= yystate && yystate < YYNSTATES);
  YY_IGNORE_USELESS_CAST_BEGIN
  *yyssp = YY_CAST (yy_state_t, yystate);
  YY_IGNORE_USELESS_CAST_END
  YY_STACK_PRINT (yyss, yyssp);

  if (yyss + yystacksize - 1 <= yyssp)
#if !defined yyoverflow && !defined YYSTACK_RELOCATE
    YYNOMEM;
#else
    {
      /* Get the current used size of the three stacks, in elements.  */
      YYPTRDIFF_T yysize = yyssp - yyss + 1;

# if defined yyoverflow
      {
        /* Give user a chance to reallocate the stack.  Use copies of
           these so that the &'s don't force the real ones into
           memory.  */
        yy_state_t *yyss1 = yyss;
        YYSTYPE *yyvs1 = yyvs;

        /* Each stack pointer address is followed by the size of the
           data in use in that stack, in bytes.  This used to be a
           conditional around just the two extra args, but that might
           be undefined if yyoverflow is a macro.  */
        yyoverflow (YY_("memory exhausted"),
                    &yyss1, yysize * YYSIZEOF (*yyssp),
                    &yyvs1, yysize * YYSIZEOF (*yyvsp),
                    &yystacksize);
        yyss = yyss1;
        yyvs = yyvs1;
      }
# else /* defined YYSTACK_RELOCATE */
      /* Extend the stack our own way.  */
      if (YYMAXDEPTH <= yystacksize)
        YYNOMEM;
      yystacksize *= 2;
      if (YYMAXDEPTH < yystacksize)
        yystacksize = YYMAXDEPTH;

      {
        yy_state_t *yyss1 = yyss;
        union yyalloc *yyptr =
          YY_CAST (union yyalloc *,
                   YYSTACK_ALLOC (YY_CAST (YYSIZE_T, YYSTACK_BYTES (yystacksize))));
        if (! yyptr)
          YYNOMEM;
        YYSTACK_RELOCATE (yyss_alloc, yyss);
        YYSTACK_RELOCATE (yyvs_alloc, yyvs);
#  undef YYSTACK_RELOCATE
        if (yyss1 != yyssa)
          YYSTACK_FREE (yyss1);
      }
# endif

      yyssp = yyss + yysize - 1;
      yyvsp = yyvs + yysize - 1;

      YY_IGNORE_USELESS_CAST_BEGIN
      YYDPRINTF ((stderr, "Stack size increased to %ld\n",
                  YY_CAST (long, yystacksize)));
      YY_IGNORE_USELESS_CAST_END

      if (yyss + yystacksize - 1 <= yyssp)
        YYABORT;
    }
#endif /* !defined yyoverflow && !defined YYSTACK_RELOCATE */


  if (yystate == YYFINAL)
    YYACCEPT;

  goto yybackup;


/*-----------.
| yybackup.  |
`-----------*/
yybackup:
  /* Do appropriate processing given the current state.  Read a
     lookahead token if we need one and don't already have one.  */

  /* First try to decide what to do without reference to lookahead token.  */
  yyn = yypact[yystate];
  if (yypact_value_is_default (yyn))
    goto yydefault;

  /* Not known => get a lookahead token if don't already have one.  */

  /* YYCHAR is either empty, or end-of-input, or a valid lookahead.  */
  if (yychar == YYEMPTY)
    {
      YYDPRINTF ((stderr, "Reading a token\n"));
      yychar = yylex (&yylval, scanner);
    }

  if (yychar <= YYEOF)
    {
      yychar = YYEOF;
      yytoken = YYSYMBOL_YYEOF;
      YYDPRINTF ((stderr, "Now at end of input.\n"));
    }
  else if (yychar == YYerror)
    {
      /* The scanner already issued an error message, process directly
         to error recovery.  But do not keep the error token as
         lookahead, it is too special and may lead us to an endless
         loop in error recovery. */
      yychar = YYUNDEF;
      yytoken = YYSYMBOL_YYerror;
      goto yyerrlab1;
    }
  else
    {
      yytoken = YYTRANSLATE (yychar);
      YY_SYMBOL_PRINT ("Next token is", yytoken, &yylval, &yylloc);
    }

  /* If the proper action on seeing token YYTOKEN is to reduce or to
     detect an error, take that action.  */
  yyn += yytoken;
  if (yyn < 0 || YYLAST < yyn || yycheck[yyn] != yytoken)
    goto yydefault;
  yyn = yytable[yyn];
  if (yyn <= 0)
    {
      if (yytable_value_is_error (yyn))
        goto yyerrlab;
      yyn = -yyn;
      goto yyreduce;
    }

  /* Count tokens shifted since error; after three, turn off error
     status.  */
  if (yyerrstatus)
    yyerrstatus--;

  /* Shift the lookahead token.  */
  YY_SYMBOL_PRINT ("Shifting", yytoken, &yylval, &yylloc);
  yystate = yyn;
  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  *++yyvsp = yylval;
  YY_IGNORE_MAYBE_UNINITIALIZED_END

  /* Discard the shifted token.  */
  yychar = YYEMPTY;
  goto yynewstate;


/*-----------------------------------------------------------.
| yydefault -- do the default action for the current state.  |
`-----------------------------------------------------------*/
yydefault:
  yyn = yydefact[yystate];
  if (yyn == 0)
    goto yyerrlab;
  goto yyreduce;


/*-----------------------------.
| yyreduce -- do a reduction.  |
`-----------------------------*/
yyreduce:
  /* yyn is the number of a rule to reduce with.  */
  yylen = yyr2[yyn];

  /* If YYLEN is nonzero, implement the default value of the action:
     '$$ = $1'.

     Otherwise, the following line sets YYVAL to garbage.
     This behavior is undocumented and Bison
     users should not rely upon it.  Assigning to YYVAL
     unconditionally makes the parser a bit smaller, and it avoids a
     GCC warning that YYVAL may be used uninitialized.  */
  yyval = yyvsp[1-yylen];


  YY_REDUCE_PRINT (yyn);
  switch (yyn)
    {
  case 2: /* Start: Predicate  */
#line 209 "NSPredicateParser.ym"
            { *predicate = (yyvsp[0].predicate); }
#line 1319 "NSPredicateParser.tab.c"
    break;

  case 3: /* Predicate: ComparisonPredicate  */
#line 212 "NSPredicateParser.ym"
                          { (yyval.predicate) = (yyvsp[0].predicate); }
#line 1325 "NSPredicateParser.tab.c"
    break;

  case 4: /* Predicate: CompoundPredicate  */
#line 213 "NSPredicateParser.ym"
                          { (yyval.predicate) = (yyvsp[0].predicate); }
#line 1331 "NSPredicateParser.tab.c"
    break;

  case 5: /* Predicate: TRUE_PREDICATE  */
#line 214 "NSPredicateParser.ym"
                          { (yyval.predicate) = truePredicate; }
#line 1337 "NSPredicateParser.tab.c"
    break;

  case 6: /* Predicate: FALSE_PREDICATE  */
#line 215 "NSPredicateParser.ym"
                          { (yyval.predicate) = falsePredicate; }
#line 1343 "NSPredicateParser.tab.c"
    break;

  case 7: /* Predicate: LPAREN Predicate RPAREN  */
#line 216 "NSPredicateParser.ym"
                          { (yyval.predicate) = (yyvsp[-1].predicate); }
#line 1349 "NSPredicateParser.tab.c"
    break;

  case 8: /* CompoundPredicate: Predicate AND Predicate  */
#line 219 "NSPredicateParser.ym"
                          { (yyval.predicate) = [NSCompoundPredicate andPredicateWithSubpredicates:[NSArray arrayWithObjects:(yyvsp[-2].predicate), (yyvsp[0].predicate), nil]]; }
#line 1355 "NSPredicateParser.tab.c"
    break;

  case 9: /* CompoundPredicate: Predicate OR Predicate  */
#line 220 "NSPredicateParser.ym"
                          { (yyval.predicate) = [NSCompoundPredicate orPredicateWithSubpredicates:[NSArray arrayWithObjects:(yyvsp[-2].predicate), (yyvsp[0].predicate), nil]]; }
#line 1361 "NSPredicateParser.tab.c"
    break;

  case 10: /* CompoundPredicate: NOT Predicate  */
#line 221 "NSPredicateParser.ym"
                          { (yyval.predicate) = [NSCompoundPredicate notPredicateWithSubpredicate:(yyvsp[0].predicate)]; }
#line 1367 "NSPredicateParser.tab.c"
    break;

  case 11: /* ComparisonPredicate: UnqualifiedComparisonPredicate  */
#line 224 "NSPredicateParser.ym"
                                      { (yyval.predicate) = comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSDirectPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector); }
#line 1373 "NSPredicateParser.tab.c"
    break;

  case 12: /* ComparisonPredicate: ANY UnqualifiedComparisonPredicate  */
#line 225 "NSPredicateParser.ym"
                                      { (yyval.predicate) = comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSAnyPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector); }
#line 1379 "NSPredicateParser.tab.c"
    break;

  case 13: /* ComparisonPredicate: SOME UnqualifiedComparisonPredicate  */
#line 226 "NSPredicateParser.ym"
                                      { (yyval.predicate) = comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSAnyPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector); }
#line 1385 "NSPredicateParser.tab.c"
    break;

  case 14: /* ComparisonPredicate: ALL UnqualifiedComparisonPredicate  */
#line 227 "NSPredicateParser.ym"
                                      { (yyval.predicate) = comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSAllPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector); }
#line 1391 "NSPredicateParser.tab.c"
    break;

  case 15: /* ComparisonPredicate: NONE UnqualifiedComparisonPredicate  */
#line 228 "NSPredicateParser.ym"
                                      { (yyval.predicate) = [NSCompoundPredicate notPredicateWithSubpredicate:comparisonPredicate((yyvsp[0].comparison).lhs, (yyvsp[0].comparison).rhs, NSAnyPredicateModifier, (yyvsp[0].comparison).type, (yyvsp[0].comparison).options, (yyvsp[0].comparison).customSelector)]; }
#line 1397 "NSPredicateParser.tab.c"
    break;

  case 16: /* UnqualifiedComparisonPredicate: Expression Operator Expression  */
#line 231 "NSPredicateParser.ym"
                                 { (yyval.comparison).lhs = (yyvsp[-2].expression); (yyval.comparison).rhs = (yyvsp[0].expression); (yyval.comparison).type = (yyvsp[-1].operator).type; (yyval.comparison).options = (yyvsp[-1].operator).options; (yyval.comparison).customSelector = (yyvsp[-1].operator).customSelector; }
#line 1403 "NSPredicateParser.tab.c"
    break;

  case 17: /* Operator: BETWEEN  */
#line 234 "NSPredicateParser.ym"
                      { (yyval.operator).type = NSBetweenPredicateOperatorType; (yyval.operator).options = 0; (yyval.operator).customSelector = NULL; }
#line 1409 "NSPredicateParser.tab.c"
    break;

  case 18: /* Operator: OperatorWithOptions  */
#line 235 "NSPredicateParser.ym"
                      { (yyval.operator) = (yyvsp[0].operator); (yyval.operator).customSelector = NULL; }
#line 1415 "NSPredicateParser.tab.c"
    break;

  case 19: /* Operator: CUSTOM_SELECTOR  */
#line 236 "NSPredicateParser.ym"
                      { (yyval.operator).type = NSCustomSelectorPredicateOperatorType; (yyval.operator).options = 0; (yyval.operator).customSelector = NSSelectorFromString((yyvsp[0].string)); }
#line 1421 "NSPredicateParser.tab.c"
    break;

  case 20: /* OperatorWithOptions: OperatorType  */
#line 239 "NSPredicateParser.ym"
                                          { (yyval.operator).type = (yyvsp[0].operatorType); (yyval.operator).options = 0; (yyval.operator).customSelector = NULL; }
#line 1427 "NSPredicateParser.tab.c"
    break;

  case 21: /* OperatorWithOptions: OperatorType LSQUARE IDENTIFIER RSQUARE  */
#line 240 "NSPredicateParser.ym"
                                          { (yyval.operator).type = (yyvsp[-3].operatorType); (yyval.operator).options = parseComparisonOptions((yyvsp[-1].string)); (yyval.operator).customSelector = NULL; }
#line 1433 "NSPredicateParser.tab.c"
    break;

  case 22: /* OperatorType: EQUAL  */
#line 243 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSEqualToPredicateOperatorType; }
#line 1439 "NSPredicateParser.tab.c"
    break;

  case 23: /* OperatorType: NOT_EQUAL  */
#line 244 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSNotEqualToPredicateOperatorType; }
#line 1445 "NSPredicateParser.tab.c"
    break;

  case 24: /* OperatorType: LESS_THAN  */
#line 245 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSLessThanPredicateOperatorType; }
#line 1451 "NSPredicateParser.tab.c"
    break;

  case 25: /* OperatorType: GREATER_THAN  */
#line 246 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSGreaterThanPredicateOperatorType; }
#line 1457 "NSPredicateParser.tab.c"
    break;

  case 26: /* OperatorType: LESS_THAN_OR_EQUAL  */
#line 247 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSLessThanOrEqualToPredicateOperatorType; }
#line 1463 "NSPredicateParser.tab.c"
    break;

  case 27: /* OperatorType: GREATER_THAN_OR_EQUAL  */
#line 248 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSGreaterThanOrEqualToPredicateOperatorType; }
#line 1469 "NSPredicateParser.tab.c"
    break;

  case 28: /* OperatorType: CONTAINS  */
#line 249 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSContainsPredicateOperatorType; }
#line 1475 "NSPredicateParser.tab.c"
    break;

  case 29: /* OperatorType: IN  */
#line 250 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSInPredicateOperatorType; }
#line 1481 "NSPredicateParser.tab.c"
    break;

  case 30: /* OperatorType: BEGINS_WITH  */
#line 251 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSBeginsWithPredicateOperatorType; }
#line 1487 "NSPredicateParser.tab.c"
    break;

  case 31: /* OperatorType: ENDS_WITH  */
#line 252 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSEndsWithPredicateOperatorType; }
#line 1493 "NSPredicateParser.tab.c"
    break;

  case 32: /* OperatorType: LIKE  */
#line 253 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSLikePredicateOperatorType; }
#line 1499 "NSPredicateParser.tab.c"
    break;

  case 33: /* OperatorType: MATCHES  */
#line 254 "NSPredicateParser.ym"
                        { (yyval.operatorType) = NSMatchesPredicateOperatorType; }
#line 1505 "NSPredicateParser.tab.c"
    break;

  case 34: /* Expression: BinaryExpression  */
#line 257 "NSPredicateParser.ym"
                                          { (yyval.expression) = (yyvsp[0].expression); }
#line 1511 "NSPredicateParser.tab.c"
    break;

  case 35: /* Expression: IDENTIFIER LPAREN RPAREN  */
#line 258 "NSPredicateParser.ym"
                                          { (yyval.expression) = [[[NSFunctionExpression alloc] initWithSelector:selectorFromIdentifier((yyvsp[-2].string), 0) argumentArray:[NSArray array]] autorelease]; }
#line 1517 "NSPredicateParser.tab.c"
    break;

  case 36: /* Expression: IDENTIFIER LPAREN ExpressionList RPAREN  */
#line 259 "NSPredicateParser.ym"
                                          { (yyval.expression) = [[[NSFunctionExpression alloc] initWithSelector:selectorFromIdentifier((yyvsp[-3].string), [(yyvsp[-1].mutableArray) count]) argumentArray:(yyvsp[-1].mutableArray)] autorelease]; }
#line 1523 "NSPredicateParser.tab.c"
    break;

  case 37: /* Expression: SUBQUERY LPAREN Expression COMMA Variable COMMA Predicate RPAREN  */
#line 260 "NSPredicateParser.ym"
                                                                   { (yyval.expression) = [NSExpression expressionForSubquery:(yyvsp[-5].expression) usingIteratorVariable:(yyvsp[-3].string) predicate:(yyvsp[-1].predicate)]; }
#line 1529 "NSPredicateParser.tab.c"
    break;

  case 38: /* Expression: Variable ASSIGN Expression  */
#line 261 "NSPredicateParser.ym"
                                          { (yyval.expression) = [[[NSVariableAssignmentExpression alloc] initWithAssignmentVariable:(yyvsp[-2].string) expression:(yyvsp[0].expression)] autorelease]; }
#line 1535 "NSPredicateParser.tab.c"
    break;

  case 39: /* Expression: KeypathExpression  */
#line 262 "NSPredicateParser.ym"
                                          { (yyval.expression) = (yyvsp[0].expression); }
#line 1541 "NSPredicateParser.tab.c"
    break;

  case 40: /* Expression: ValueExpression  */
#line 263 "NSPredicateParser.ym"
                                          { (yyval.expression) = (yyvsp[0].expression); }
#line 1547 "NSPredicateParser.tab.c"
    break;

  case 41: /* Expression: LPAREN Expression RPAREN  */
#line 264 "NSPredicateParser.ym"
                                          { (yyval.expression) = (yyvsp[-1].expression); }
#line 1553 "NSPredicateParser.tab.c"
    break;

  case 42: /* BinaryExpression: Expression POWER Expression  */
#line 267 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(raise_toPower_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1559 "NSPredicateParser.tab.c"
    break;

  case 43: /* BinaryExpression: Expression TIMES Expression  */
#line 268 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(multiply_by_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1565 "NSPredicateParser.tab.c"
    break;

  case 44: /* BinaryExpression: Expression DIVIDE Expression  */
#line 269 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(divide_by_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1571 "NSPredicateParser.tab.c"
    break;

  case 45: /* BinaryExpression: Expression PLUS Expression  */
#line 270 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(add_to_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1577 "NSPredicateParser.tab.c"
    break;

  case 46: /* BinaryExpression: Expression MINUS Expression  */
#line 271 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(from_subtract_, (yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1583 "NSPredicateParser.tab.c"
    break;

  case 47: /* BinaryExpression: MINUS Expression  */
#line 272 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(from_subtract_, zeroExpression, (yyvsp[0].expression)); }
#line 1589 "NSPredicateParser.tab.c"
    break;

  case 48: /* BinaryExpression: Expression LSQUARE Index RSQUARE  */
#line 273 "NSPredicateParser.ym"
                                   { (yyval.expression) = binaryFunc(objectFrom_withIndex_, (yyvsp[-3].expression), (yyvsp[-1].expression)); }
#line 1595 "NSPredicateParser.tab.c"
    break;

  case 49: /* Index: Expression  */
#line 276 "NSPredicateParser.ym"
             { (yyval.expression) = (yyvsp[0].expression); }
#line 1601 "NSPredicateParser.tab.c"
    break;

  case 50: /* Index: FIRST  */
#line 277 "NSPredicateParser.ym"
             { (yyval.expression) = firstExpression; }
#line 1607 "NSPredicateParser.tab.c"
    break;

  case 51: /* Index: LAST  */
#line 278 "NSPredicateParser.ym"
             { (yyval.expression) = lastExpression; }
#line 1613 "NSPredicateParser.tab.c"
    break;

  case 52: /* Index: SIZE  */
#line 279 "NSPredicateParser.ym"
             { (yyval.expression) = sizeExpression; }
#line 1619 "NSPredicateParser.tab.c"
    break;

  case 53: /* KeypathExpression: IDENTIFIER  */
#line 282 "NSPredicateParser.ym"
                               { (yyval.expression) = [NSExpression expressionForKeyPath:(yyvsp[0].string)]; }
#line 1625 "NSPredicateParser.tab.c"
    break;

  case 54: /* KeypathExpression: AT IDENTIFIER  */
#line 283 "NSPredicateParser.ym"
                               { (yyval.expression) = [NSExpression expressionForKeyPath:[(yyvsp[-1].string) stringByAppendingString:(yyvsp[0].string)]]; }
#line 1631 "NSPredicateParser.tab.c"
    break;

  case 55: /* KeypathExpression: Expression PERIOD Expression  */
#line 284 "NSPredicateParser.ym"
                               { (yyval.expression) = concatKeypathExpressions((yyvsp[-2].expression), (yyvsp[0].expression)); }
#line 1637 "NSPredicateParser.tab.c"
    break;

  case 56: /* ValueExpression: STRING  */
#line 287 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSConstantValueExpression alloc] initWithObject:(yyvsp[0].string)] autorelease]; }
#line 1643 "NSPredicateParser.tab.c"
    break;

  case 57: /* ValueExpression: NUMBER  */
#line 288 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSConstantValueExpression alloc] initWithObject:(yyvsp[0].number)] autorelease]; }
#line 1649 "NSPredicateParser.tab.c"
    break;

  case 58: /* ValueExpression: PERCENT Format  */
#line 289 "NSPredicateParser.ym"
                               { (yyval.expression) = (yyvsp[0].expression); }
#line 1655 "NSPredicateParser.tab.c"
    break;

  case 59: /* ValueExpression: Variable  */
#line 290 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSVariableExpression alloc] initWithObject:(yyvsp[0].string)] autorelease]; }
#line 1661 "NSPredicateParser.tab.c"
    break;

  case 60: /* ValueExpression: NULL_TOK  */
#line 291 "NSPredicateParser.ym"
                               { (yyval.expression) = nullExpression; }
#line 1667 "NSPredicateParser.tab.c"
    break;

  case 61: /* ValueExpression: TRUE_TOK  */
#line 292 "NSPredicateParser.ym"
                               { (yyval.expression) = yesExpression; }
#line 1673 "NSPredicateParser.tab.c"
    break;

  case 62: /* ValueExpression: FALSE_TOK  */
#line 293 "NSPredicateParser.ym"
                               { (yyval.expression) = noExpression; }
#line 1679 "NSPredicateParser.tab.c"
    break;

  case 63: /* ValueExpression: SELF  */
#line 294 "NSPredicateParser.ym"
                               { (yyval.expression) = selfExpression; }
#line 1685 "NSPredicateParser.tab.c"
    break;

  case 64: /* ValueExpression: LCURLY RCURLY  */
#line 295 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSAggregateExpression alloc] initWithCollection:[NSArray array]] autorelease]; }
#line 1691 "NSPredicateParser.tab.c"
    break;

  case 65: /* ValueExpression: LCURLY ExpressionList RCURLY  */
#line 296 "NSPredicateParser.ym"
                               { (yyval.expression) = [[[NSAggregateExpression alloc] initWithCollection:(yyvsp[-1].mutableArray)] autorelease]; }
#line 1697 "NSPredicateParser.tab.c"
    break;

  case 66: /* ExpressionList: Expression  */
#line 299 "NSPredicateParser.ym"
                                  { (yyval.mutableArray) = [NSMutableArray arrayWithObject:(yyvsp[0].expression)]; }
#line 1703 "NSPredicateParser.tab.c"
    break;

  case 67: /* ExpressionList: ExpressionList COMMA Expression  */
#line 300 "NSPredicateParser.ym"
                                  { [(yyvsp[-2].mutableArray) addObject:(yyvsp[0].expression)]; (yyval.mutableArray) = (yyvsp[-2].mutableArray); }
#line 1709 "NSPredicateParser.tab.c"
    break;

  case 68: /* Format: AT  */
#line 303 "NSPredicateParser.ym"
             { (yyval.expression) = coerceObjectToExpression(args, (yyvsp[0].string)); }
#line 1715 "NSPredicateParser.tab.c"
    break;

  case 69: /* Format: IDENTIFIER  */
#line 304 "NSPredicateParser.ym"
             { (yyval.expression) = coerceObjectToExpression(args, (yyvsp[0].string)); }
#line 1721 "NSPredicateParser.tab.c"
    break;

  case 70: /* Variable: DOLLAR IDENTIFIER  */
#line 307 "NSPredicateParser.ym"
                    { (yyval.string) = (yyvsp[0].string); }
#line 1727 "NSPredicateParser.tab.c"
    break;


#line 1731 "NSPredicateParser.tab.c"

      default: break;
    }
  /* User semantic actions sometimes alter yychar, and that requires
     that yytoken be updated with the new translation.  We take the
     approach of translating immediately before every use of yytoken.
     One alternative is translating here after every semantic action,
     but that translation would be missed if the semantic action invokes
     YYABORT, YYACCEPT, or YYERROR immediately after altering yychar or
     if it invokes YYBACKUP.  In the case of YYABORT or YYACCEPT, an
     incorrect destructor might then be invoked immediately.  In the
     case of YYERROR or YYBACKUP, subsequent parser actions might lead
     to an incorrect destructor call or verbose syntax error message
     before the lookahead is translated.  */
  YY_SYMBOL_PRINT ("-> $$ =", YY_CAST (yysymbol_kind_t, yyr1[yyn]), &yyval, &yyloc);

  YYPOPSTACK (yylen);
  yylen = 0;

  *++yyvsp = yyval;

  /* Now 'shift' the result of the reduction.  Determine what state
     that goes to, based on the state we popped back to and the rule
     number reduced by.  */
  {
    const int yylhs = yyr1[yyn] - YYNTOKENS;
    const int yyi = yypgoto[yylhs] + *yyssp;
    yystate = (0 <= yyi && yyi <= YYLAST && yycheck[yyi] == *yyssp
               ? yytable[yyi]
               : yydefgoto[yylhs]);
  }

  goto yynewstate;


/*--------------------------------------.
| yyerrlab -- here on detecting error.  |
`--------------------------------------*/
yyerrlab:
  /* Make sure we have latest lookahead translation.  See comments at
     user semantic actions for why this is necessary.  */
  yytoken = yychar == YYEMPTY ? YYSYMBOL_YYEMPTY : YYTRANSLATE (yychar);
  /* If not already recovering from an error, report this error.  */
  if (!yyerrstatus)
    {
      ++yynerrs;
      yyerror (scanner, args, predicate, YY_("syntax error"));
    }

  if (yyerrstatus == 3)
    {
      /* If just tried and failed to reuse lookahead token after an
         error, discard it.  */

      if (yychar <= YYEOF)
        {
          /* Return failure if at end of input.  */
          if (yychar == YYEOF)
            YYABORT;
        }
      else
        {
          yydestruct ("Error: discarding",
                      yytoken, &yylval, scanner, args, predicate);
          yychar = YYEMPTY;
        }
    }

  /* Else will try to reuse lookahead token after shifting the error
     token.  */
  goto yyerrlab1;


/*---------------------------------------------------.
| yyerrorlab -- error raised explicitly by YYERROR.  |
`---------------------------------------------------*/
yyerrorlab:
  /* Pacify compilers when the user code never invokes YYERROR and the
     label yyerrorlab therefore never appears in user code.  */
  if (0)
    YYERROR;
  ++yynerrs;

  /* Do not reclaim the symbols of the rule whose action triggered
     this YYERROR.  */
  YYPOPSTACK (yylen);
  yylen = 0;
  YY_STACK_PRINT (yyss, yyssp);
  yystate = *yyssp;
  goto yyerrlab1;


/*-------------------------------------------------------------.
| yyerrlab1 -- common code for both syntax error and YYERROR.  |
`-------------------------------------------------------------*/
yyerrlab1:
  yyerrstatus = 3;      /* Each real token shifted decrements this.  */

  /* Pop stack until we find a state that shifts the error token.  */
  for (;;)
    {
      yyn = yypact[yystate];
      if (!yypact_value_is_default (yyn))
        {
          yyn += YYSYMBOL_YYerror;
          if (0 <= yyn && yyn <= YYLAST && yycheck[yyn] == YYSYMBOL_YYerror)
            {
              yyn = yytable[yyn];
              if (0 < yyn)
                break;
            }
        }

      /* Pop the current state because it cannot handle the error token.  */
      if (yyssp == yyss)
        YYABORT;


      yydestruct ("Error: popping",
                  YY_ACCESSING_SYMBOL (yystate), yyvsp, scanner, args, predicate);
      YYPOPSTACK (1);
      yystate = *yyssp;
      YY_STACK_PRINT (yyss, yyssp);
    }

  YY_IGNORE_MAYBE_UNINITIALIZED_BEGIN
  *++yyvsp = yylval;
  YY_IGNORE_MAYBE_UNINITIALIZED_END


  /* Shift the error token.  */
  YY_SYMBOL_PRINT ("Shifting", YY_ACCESSING_SYMBOL (yyn), yyvsp, yylsp);

  yystate = yyn;
  goto yynewstate;


/*-------------------------------------.
| yyacceptlab -- YYACCEPT comes here.  |
`-------------------------------------*/
yyacceptlab:
  yyresult = 0;
  goto yyreturnlab;


/*-----------------------------------.
| yyabortlab -- YYABORT comes here.  |
`-----------------------------------*/
yyabortlab:
  yyresult = 1;
  goto yyreturnlab;


/*-----------------------------------------------------------.
| yyexhaustedlab -- YYNOMEM (memory exhaustion) comes here.  |
`-----------------------------------------------------------*/
yyexhaustedlab:
  yyerror (scanner, args, predicate, YY_("memory exhausted"));
  yyresult = 2;
  goto yyreturnlab;


/*----------------------------------------------------------.
| yyreturnlab -- parsing is finished, clean up and return.  |
`----------------------------------------------------------*/
yyreturnlab:
  if (yychar != YYEMPTY)
    {
      /* Make sure we have latest lookahead translation.  See comments at
         user semantic actions for why this is necessary.  */
      yytoken = YYTRANSLATE (yychar);
      yydestruct ("Cleanup: discarding lookahead",
                  yytoken, &yylval, scanner, args, predicate);
    }
  /* Do not reclaim the symbols of the rule whose action triggered
     this YYABORT or YYACCEPT.  */
  YYPOPSTACK (yylen);
  YY_STACK_PRINT (yyss, yyssp);
  while (yyssp != yyss)
    {
      yydestruct ("Cleanup: popping",
                  YY_ACCESSING_SYMBOL (+*yyssp), yyvsp, scanner, args, predicate);
      YYPOPSTACK (1);
    }
#ifndef yyoverflow
  if (yyss != yyssa)
    YYSTACK_FREE (yyss);
#endif

  return yyresult;
}

#line 309 "NSPredicateParser.ym"


#pragma clang diagnostic pop

static NSPredicate *comparisonPredicate(NSExpression *lhs, NSExpression *rhs, NSComparisonPredicateModifier modifier, NSPredicateOperatorType type, NSComparisonPredicateOptions options, SEL customSelector)
{
    if (type == NSCustomSelectorPredicateOperatorType)
    {
        NSPredicateOperator *predicateOperator = [NSPredicateOperator operatorWithCustomSelector:customSelector modifier:modifier];
        return [NSComparisonPredicate predicateWithPredicateOperator:predicateOperator leftExpression:lhs rightExpression:rhs];
    }

    return [NSComparisonPredicate predicateWithLeftExpression:lhs rightExpression:rhs modifier:modifier type:type options:options];
}

static NSFunctionExpression *binaryFunc(SEL selector, NSExpression *lhs, NSExpression *rhs)
{
    return [[[NSFunctionExpression alloc] initWithSelector:selector argumentArray:[NSArray arrayWithObjects:lhs, rhs, nil]] autorelease];
}

static NSExpression *concatKeypathExpressions(NSExpression *lhs, NSExpression *rhs)
{
    NSExpression *operand = lhs;
    NSString *keyPath = [rhs keyPath];

    if ([lhs isKindOfClass:[NSSelfExpression class]])
    {
        operand = nil;
    }
    else if ([lhs isKindOfClass:[NSKeyPathExpression class]])
    {
        // Extend an existing key path; it keeps its own operand (self, or e.g. a variable).
        operand = [lhs operand];
        keyPath = [NSString stringWithFormat:@"%@.%@", [[(NSKeyPathExpression *)lhs pathExpression] keyPath], keyPath];
        if ([operand isKindOfClass:[NSSelfExpression class]])
        {
            operand = nil;
        }
    }

    if (operand == nil)
    {
        return [NSExpression expressionForKeyPath:keyPath];
    }

    // Any other left side (variable, function, constant, ...) is the operand the key path applies to.
    NSExpression *pathExpression = [NSExpression _newKeyPathExpressionForString:keyPath];
    NSExpression *result = [[[NSKeyPathExpression alloc] initWithOperand:operand andKeyPath:pathExpression] autorelease];
    [pathExpression release];
    return result;
}

static SEL selectorFromIdentifier(NSString *name, NSUInteger argumentCount)
{
    static NSSet *legalNames;
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        // Bare names usable in a format string: the functions of +[_NSPredicateUtilities]
        // that take one argument (written with the trailing colon) or none.
        legalNames = [[NSSet alloc] initWithObjects: @"abs:", @"average:", @"ceiling:", @"count:",
                      @"exp:", @"floor:", @"ln:", @"log:", @"lowercase:", @"max:", @"median:",
                      @"min:", @"mode:", @"noindex:", @"now", @"onesComplement:", @"random",
                      @"randomn:", @"sqrt:", @"stddev:", @"sum:", @"trunc:", @"uppercase:", nil];
    CF_ONCE_END(once);

    if (argumentCount > 0 && ![name hasSuffix:@":"])
    {
        name = [name stringByAppendingString:@":"];
    }

    if (![legalNames member:name])
    {
        [NSException raise:NSInvalidArgumentException format:@"Illegal function name '%@' when parsing expression", name];
    }

    return NSSelectorFromString(name);
}

static __thread NSString *currentFormat;

void predicate_error(yyscan_t scanner, argBlock args, NSPredicate **predicate, const char *error)
{
    _parsePredicateError(error);
}

void _parsePredicateError(const char *error)
{
    NSString *reason = [NSString stringWithFormat:@"Unable to parse the format string \"%@\"", currentFormat ?: @""];
    NSDictionary *info = [NSDictionary dictionaryWithObject:[NSString stringWithUTF8String:error]
                                                     forKey:@"_NSPredicateParserErrorDescription"];
    [[NSException exceptionWithName:NSInvalidArgumentException reason:reason userInfo:info] raise];
}

static NSPredicate *parsePredicate(NSString *format, argBlock args)
{
    static __CFOnceToken once;
    CF_ONCE_BEGIN(once)
        truePredicate = [NSTruePredicate defaultInstance];
        falsePredicate = [NSFalsePredicate defaultInstance];

        zeroExpression = [[NSConstantValueExpression alloc] initWithObject:[NSNumber numberWithInt:0]];
        nullExpression = [[NSConstantValueExpression alloc] initWithObject:nil];
        yesExpression = [[NSConstantValueExpression alloc] initWithObject:[NSNumber numberWithBool:YES]];
        noExpression = [[NSConstantValueExpression alloc] initWithObject:[NSNumber numberWithBool:NO]];

        firstExpression = [[NSSymbolicExpression alloc] initWithString:@"FIRST"];
        lastExpression = [[NSSymbolicExpression alloc] initWithString:@"LAST"];
        sizeExpression = [[NSSymbolicExpression alloc] initWithString:@"SIZE"];

        selfExpression = [NSSelfExpression defaultInstance];

        add_to_ = sel_registerName("add:to:");
        from_subtract_ = sel_registerName("from:subtract:");
        multiply_by_ = sel_registerName("multiply:by:");
        divide_by_ = sel_registerName("divide:by:");
        raise_toPower_ = sel_registerName("raise:toPower:");
        objectFrom_withIndex_ = sel_registerName("objectFrom:withIndex:");
    CF_ONCE_END(once);

    const char *formatBytes = [format UTF8String];

    yyscan_t lexer;
    YY_BUFFER_STATE state;
    _predicate_lexer_create(formatBytes, &lexer, &state);

    NSPredicate *predicate = nil;
    NSString *previousFormat = currentFormat;
    currentFormat = format;
    @try {
        predicate_parse(lexer, args, &predicate);
    } @finally {
        currentFormat = previousFormat;
        _predicate_lexer_destroy(lexer, state);
    }

    return predicate;
}

static NSComparisonPredicateOptions parseComparisonOptions(NSString *optionString)
{
    optionString = [optionString lowercaseString];

    NSComparisonPredicateOptions options = 0;

    if ([optionString rangeOfString:@"c"].location != NSNotFound)
    {
        options |= NSCaseInsensitivePredicateOption;
    }
    if ([optionString rangeOfString:@"d"].location != NSNotFound)
    {
        options |= NSDiacriticInsensitivePredicateOption;
    }
    if ([optionString rangeOfString:@"n"].location != NSNotFound)
    {
        options |= NSNormalizedPredicateOption;
    }
    if ([optionString rangeOfString:@"l"].location != NSNotFound)
    {
        options |= NSLocaleSensitivePredicateOption;
    }

    return options;
}

// The printf-style conversions a predicate format takes besides %@ and %K: a length modifier (hh, h, l, ll, q, L)
// and a conversion character. Integers become NSNumbers (signed ones of the width the modifier gives, unsigned ones
// as long long except for h and hh), floating point ones doubles, %c and %C character codes, %s a string from a C
// string and %p an NSValue holding the pointer, as on macOS.
typedef enum {
    PredicateFormatInvalid,
    PredicateFormatInt, PredicateFormatShort, PredicateFormatChar, PredicateFormatLong, PredicateFormatLongLong,
    PredicateFormatUnsigned, PredicateFormatUnsignedShort, PredicateFormatUnsignedChar, PredicateFormatUnsignedLong,
    PredicateFormatUnsignedLongLong,
    PredicateFormatDouble, PredicateFormatLongDouble,
    PredicateFormatCharacter, PredicateFormatUnichar, PredicateFormatCString, PredicateFormatPointer,
} PredicateFormatValueKind;

static PredicateFormatValueKind predicateFormatValueKind(NSString *formatType)
{
    const char *type = [formatType UTF8String];
    size_t length = type ? strlen(type) : 0;
    if (length == 0)
    {
        return PredicateFormatInvalid;
    }
    char conversion = type[length - 1];
    size_t modifierLength = length - 1;
    enum { none, hh, h, l, ll, L } modifier;
    if (modifierLength == 0)
        modifier = none;
    else if (modifierLength == 1 && type[0] == 'h')
        modifier = h;
    else if (modifierLength == 2 && type[0] == 'h' && type[1] == 'h')
        modifier = hh;
    else if (modifierLength == 1 && type[0] == 'l')
        modifier = l;
    else if ((modifierLength == 2 && type[0] == 'l' && type[1] == 'l') || (modifierLength == 1 && type[0] == 'q'))
        modifier = ll;
    else if (modifierLength == 1 && type[0] == 'L')
        modifier = L;
    else
        return PredicateFormatInvalid;

    switch (conversion)
    {
        case 'd': case 'i':
            switch (modifier)
            {
                case none: return PredicateFormatInt;
                case h: return PredicateFormatShort;
                case hh: return PredicateFormatChar;
                case l: return PredicateFormatLong;
                case ll: return PredicateFormatLongLong;
                default: return PredicateFormatInvalid;
            }
        case 'u': case 'x': case 'X': case 'o':
            switch (modifier)
            {
                case none: return PredicateFormatUnsigned;
                case h: return PredicateFormatUnsignedShort;
                case hh: return PredicateFormatUnsignedChar;
                case l: return PredicateFormatUnsignedLong;
                case ll: return PredicateFormatUnsignedLongLong;
                default: return PredicateFormatInvalid;
            }
        case 'f': case 'F': case 'e': case 'E': case 'g': case 'G': case 'a': case 'A':
            switch (modifier)
            {
                case none: case l: return PredicateFormatDouble;
                case L: return PredicateFormatLongDouble;
                default: return PredicateFormatInvalid;
            }
        case 'c':
            return modifier == none ? PredicateFormatCharacter : PredicateFormatInvalid;
        case 'C':
            return modifier == none ? PredicateFormatUnichar : PredicateFormatInvalid;
        case 's':
            return modifier == none ? PredicateFormatCString : PredicateFormatInvalid;
        case 'p':
            return modifier == none ? PredicateFormatPointer : PredicateFormatInvalid;
        default:
            return PredicateFormatInvalid;
    }
}

// The next argument of a format type from the variable arguments, nil for a format type that takes none.
static id nextPredicateFormatArgument(va_list *arguments, NSString *formatType)
{
    if ([formatType isEqualToString:@"@"] || [formatType isEqualToString:@"K"])
    {
        return va_arg(*arguments, id);
    }
    switch (predicateFormatValueKind(formatType))
    {
        case PredicateFormatInt: return [NSNumber numberWithInt:va_arg(*arguments, int)];
        case PredicateFormatShort: return [NSNumber numberWithShort:(short)va_arg(*arguments, int)];
        case PredicateFormatChar: return [NSNumber numberWithChar:(char)va_arg(*arguments, int)];
        case PredicateFormatLong: return [NSNumber numberWithLong:va_arg(*arguments, long)];
        case PredicateFormatLongLong: return [NSNumber numberWithLongLong:va_arg(*arguments, long long)];
        case PredicateFormatUnsigned: return [NSNumber numberWithLongLong:va_arg(*arguments, unsigned int)];
        case PredicateFormatUnsignedShort: return [NSNumber numberWithInt:(unsigned short)va_arg(*arguments, int)];
        case PredicateFormatUnsignedChar: return [NSNumber numberWithInt:(unsigned char)va_arg(*arguments, int)];
        case PredicateFormatUnsignedLong: return [NSNumber numberWithUnsignedLong:va_arg(*arguments, unsigned long)];
        case PredicateFormatUnsignedLongLong: return [NSNumber numberWithUnsignedLongLong:va_arg(*arguments, unsigned long long)];
        case PredicateFormatDouble: return [NSNumber numberWithDouble:va_arg(*arguments, double)];
        case PredicateFormatLongDouble: return [NSNumber numberWithDouble:(double)va_arg(*arguments, long double)];
        case PredicateFormatCharacter: return [NSNumber numberWithChar:(char)va_arg(*arguments, int)];
        case PredicateFormatUnichar: return [NSNumber numberWithShort:(short)va_arg(*arguments, int)];
        case PredicateFormatCString:
        {
            const char *string = va_arg(*arguments, const char *);
            return string ? [NSString stringWithUTF8String:string] : nil;
        }
        case PredicateFormatPointer: return [NSValue valueWithPointer:va_arg(*arguments, void *)];
        case PredicateFormatInvalid: break;
    }
    return nil;
}

static NSExpression *coerceObjectToExpression(argBlock args, NSString *formatType)
{
    id object = args(formatType);

    if ([formatType isEqualToString:@"@"] || predicateFormatValueKind(formatType) != PredicateFormatInvalid)
    {
        return [[[NSConstantValueExpression alloc] initWithObject:object] autorelease];
    }
    if ([formatType isEqualToString:@"K"])
    {
        if (![object isNSString__])
        {
            [NSException raise:NSInvalidArgumentException format:@"Tried to substitute non-string %@ into predicate format", object];
            return nil;
        }
        return [NSExpression expressionForKeyPath:object];
    }

    [NSException raise:NSInvalidArgumentException format:@"Invalid predicate format type %@", formatType];
    return nil;
}

#if __BLOCKS__
NSPredicate *_parsePredicateArray(NSString *format, NSArray *args)
{
    NSEnumerator *argEnumerator = [args objectEnumerator];

    return parsePredicate(format, ^NSExpression *(NSString *formatType) {
        return [argEnumerator nextObject];
    });
}

NSPredicate *_parsePredicateVarArgs(NSString *format, va_list originalArgs)
{
    __block struct { va_list va_list; } args;
    va_copy(args.va_list, originalArgs);
    __block BOOL done = NO;

    NSPredicate *res = parsePredicate(format, ^ id (NSString *formatType) {
        if (done)
        {
            return nil;
        }
        id object = nextPredicateFormatArgument(&args.va_list, formatType);
        if (object == nil)
        {
            done = YES;
        }
        return object;
    });

    va_end(args.va_list);
    return res;
}
#else
static id nextArrayArgument(void *context, NSString *formatType)
{
    return [(NSEnumerator *)context nextObject];
}

NSPredicate *_parsePredicateArray(NSString *format, NSArray *argumentArray)
{
    NSEnumerator *argEnumerator = [argumentArray objectEnumerator];
    struct _PredicateArguments arguments = { nextArrayArgument, argEnumerator };
    return parsePredicate(format, &arguments);
}

struct VarArgsContext {
    va_list va_list;
    BOOL done;
};

static id nextVarArgument(void *context, NSString *formatType)
{
    struct VarArgsContext *args = (struct VarArgsContext *)context;
    if (args->done)
    {
        return nil;
    }
    id object = nextPredicateFormatArgument(&args->va_list, formatType);
    if (object == nil)
    {
        args->done = YES;
    }
    return object;
}

NSPredicate *_parsePredicateVarArgs(NSString *format, va_list originalArgs)
{
    struct VarArgsContext context;
    va_copy(context.va_list, originalArgs);
    context.done = NO;
    struct _PredicateArguments arguments = { nextVarArgument, &context };
    NSPredicate *res = parsePredicate(format, &arguments);
    va_end(context.va_list);
    return res;
}
#endif /* __BLOCKS__ */
